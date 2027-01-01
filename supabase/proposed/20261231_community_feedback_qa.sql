-- Candidate only; apply to Pruebas after review, never production by default.
begin;
create schema vetdosis_community_internal;
revoke all on schema vetdosis_community_internal from public;
grant usage on schema vetdosis_community_internal to anon, authenticated;
create table vetdosis_community_internal.settings (
 singleton boolean primary key default true check(singleton),
 enabled boolean not null default false
);
insert into vetdosis_community_internal.settings default values;
create table vetdosis_community_internal.qa_allowlist (
 author_id uuid primary key references auth.users(id) on delete cascade,
 expires_at timestamptz not null
);
create table vetdosis_community_internal.posts (
 id uuid primary key default gen_random_uuid(), author_id uuid not null references auth.users(id) on delete cascade,
 category text not null check(category in ('bug','idea','opinion')),
 title text not null check(length(btrim(title)) between 4 and 120),
 body text not null check(length(btrim(body)) between 10 and 2000),
 moderation text not null default 'pending' check(moderation in ('pending','published','rejected')),
 status text not null default 'received' check(status in ('received','review','resolved')),
 created_at timestamptz not null default clock_timestamp()
);
create table vetdosis_community_internal.replies (
 id uuid primary key default gen_random_uuid(), post_id uuid not null references vetdosis_community_internal.posts(id) on delete cascade,
 author_id uuid not null references auth.users(id) on delete cascade,
 body text not null check(length(btrim(body)) between 4 and 1000),
 moderation text not null default 'pending' check(moderation in ('pending','published','rejected')),
 created_at timestamptz not null default clock_timestamp()
);
create table vetdosis_community_internal.votes(
 post_id uuid references vetdosis_community_internal.posts(id) on delete cascade,
 author_id uuid references auth.users(id) on delete cascade,
 primary key(post_id,author_id)
);
create table vetdosis_community_internal.ratings(
 author_id uuid primary key references auth.users(id) on delete cascade,
 stars smallint not null check(stars between 1 and 5)
);
create table vetdosis_community_internal.events(
 author_id uuid not null references auth.users(id) on delete cascade,
 action text not null, created_at timestamptz not null default clock_timestamp()
);
create index on vetdosis_community_internal.events(author_id,action,created_at);
create index on vetdosis_community_internal.posts(moderation,created_at);
create index on vetdosis_community_internal.replies(post_id,moderation,created_at);
alter table vetdosis_community_internal.settings enable row level security;
alter table vetdosis_community_internal.qa_allowlist enable row level security;
alter table vetdosis_community_internal.posts enable row level security;
alter table vetdosis_community_internal.replies enable row level security;
alter table vetdosis_community_internal.votes enable row level security;
alter table vetdosis_community_internal.ratings enable row level security;
alter table vetdosis_community_internal.events enable row level security;
revoke all on all tables in schema vetdosis_community_internal from public, anon, authenticated;

-- All mutation functions independently check the gate and a confirmed, non-anonymous account.
-- Serializes per account, so the daily quotas cannot be bypassed by parallel requests.
create function vetdosis_community_internal.authorize(a text, quota int) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid := auth.uid();
begin
 if not (select enabled from vetdosis_community_internal.settings where singleton) then raise exception 'community_disabled'; end if;
 if u is null or not exists(select 1 from auth.users where id=u and email_confirmed_at is not null and not coalesce(is_anonymous,false)) then raise exception 'community_login_required'; end if;
 if not exists(select 1 from vetdosis_community_internal.qa_allowlist where author_id=u and expires_at>now()) then raise exception 'community_qa_only'; end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,426108));
 if (select count(*) from vetdosis_community_internal.events where author_id=u and action=a and created_at>=now()-interval '24 hours') >= quota then raise exception 'community_rate_limited'; end if;
 delete from vetdosis_community_internal.events where author_id=u and created_at<now()-interval '24 hours';
 insert into vetdosis_community_internal.events(author_id,action) values(u,a);
 return u;
end $$;

create function vetdosis_community_internal.read_board() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare u uuid := auth.uid(); result jsonb;
begin
 if not (select enabled from vetdosis_community_internal.settings where singleton) then return jsonb_build_object('enabled',false,'posts','[]'::jsonb,'rating_count',0,'rating_average',null); end if;
 select jsonb_build_object('enabled',true,'signed_in',exists(select 1 from auth.users a join vetdosis_community_internal.qa_allowlist q on q.author_id=a.id where a.id=u and a.email_confirmed_at is not null and not coalesce(a.is_anonymous,false) and q.expires_at>now()),
 'rating_count',(select count(*) from vetdosis_community_internal.ratings),
 'rating_average',(select round(avg(stars),1) from vetdosis_community_internal.ratings),
 'my_rating',(select stars from vetdosis_community_internal.ratings where author_id=u),
 'posts',coalesce((select jsonb_agg(jsonb_build_object(
 'id',p.id,'category',p.category,'title',p.title,'body',p.body,'status',p.status,'moderation',p.moderation,
 'created_at',p.created_at,'mine',coalesce(p.author_id=u,false),
 'votes',(select count(*) from vetdosis_community_internal.votes v where v.post_id=p.id),
 'voted',exists(select 1 from vetdosis_community_internal.votes v where v.post_id=p.id and v.author_id=u),
 'replies',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'body',r.body,'moderation',r.moderation,'mine',coalesce(r.author_id=u,false),'created_at',r.created_at) order by r.created_at) from
 (select * from vetdosis_community_internal.replies where post_id=p.id and (moderation='published' or author_id=u) order by created_at limit 100) r),'[]'::jsonb)
 ) order by p.created_at desc) from
 (select * from vetdosis_community_internal.posts where moderation='published' or author_id=u order by created_at desc limit 100) p),'[]'::jsonb)) into result;
 return result;
end $$;

create function vetdosis_community_internal.post(c text,t text,b text, acknowledged boolean) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid; result uuid;
begin
 if acknowledged is distinct from true then raise exception 'community_privacy_ack_required'; end if;
 u:=vetdosis_community_internal.authorize('post',5);
 insert into vetdosis_community_internal.posts(author_id,category,title,body) values(u,c,btrim(t),btrim(b)) returning id into result;
 return result;
end $$;
create function vetdosis_community_internal.reply(p uuid,b text,acknowledged boolean) returns uuid
language plpgsql security definer set search_path = '' as $$
declare u uuid; result uuid;
begin
 if acknowledged is distinct from true then raise exception 'community_privacy_ack_required'; end if;
 u:=vetdosis_community_internal.authorize('reply',20);
 if not exists(select 1 from vetdosis_community_internal.posts where id=p and moderation='published') then raise exception 'community_post_unavailable'; end if;
 insert into vetdosis_community_internal.replies(post_id,author_id,body) values(p,u,btrim(b)) returning id into result;
 return result;
end $$;
create function vetdosis_community_internal.vote(p uuid, desired boolean) returns boolean
language plpgsql security definer set search_path = '' as $$
declare u uuid;
begin
 if desired is null then raise exception 'community_invalid_vote'; end if;
 u:=vetdosis_community_internal.authorize('vote',50);
 if not exists(select 1 from vetdosis_community_internal.posts where id=p and moderation='published') then raise exception 'community_post_unavailable'; end if;
 if desired then insert into vetdosis_community_internal.votes values(p,u) on conflict do nothing;
 else delete from vetdosis_community_internal.votes where post_id=p and author_id=u; end if;
 return desired;
end $$;
create function vetdosis_community_internal.rate(s smallint) returns smallint
language plpgsql security definer set search_path = '' as $$
declare u uuid;
begin
 u:=vetdosis_community_internal.authorize('rate',5);
 insert into vetdosis_community_internal.ratings values(u,s) on conflict(author_id) do update set stars=excluded.stars;
 return s;
end $$;
revoke all on all functions in schema vetdosis_community_internal from public, anon, authenticated;
grant execute on function vetdosis_community_internal.read_board() to anon, authenticated;
grant execute on function vetdosis_community_internal.post(text,text,text,boolean), vetdosis_community_internal.reply(uuid,text,boolean), vetdosis_community_internal.vote(uuid,boolean), vetdosis_community_internal.rate(smallint) to authenticated;
-- Public RPCs are invokers, not privileged. Private helpers are not Data API exposed.
create function public.community_board() returns jsonb language sql stable security invoker set search_path='' as $$select vetdosis_community_internal.read_board()$$;
create function public.community_post(category text,title text,body text,acknowledged boolean) returns uuid language sql security invoker set search_path='' as $$select vetdosis_community_internal.post(category,title,body,acknowledged)$$;
create function public.community_reply(post_id uuid,body text,acknowledged boolean) returns uuid language sql security invoker set search_path='' as $$select vetdosis_community_internal.reply(post_id,body,acknowledged)$$;
create function public.community_vote(post_id uuid,desired boolean) returns boolean language sql security invoker set search_path='' as $$select vetdosis_community_internal.vote(post_id,desired)$$;
create function public.community_rate(stars int) returns smallint language sql security invoker set search_path='' as $$select vetdosis_community_internal.rate(stars::smallint)$$;
revoke all on function public.community_board(), public.community_post(text,text,text,boolean), public.community_reply(uuid,text,boolean), public.community_vote(uuid,boolean), public.community_rate(int) from public, anon, authenticated;
grant execute on function public.community_board() to anon, authenticated;
grant execute on function public.community_post(text,text,text,boolean),public.community_reply(uuid,text,boolean),public.community_vote(uuid,boolean),public.community_rate(int) to authenticated;
commit;
