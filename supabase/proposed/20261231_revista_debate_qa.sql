-- Depends on Community + moderation (#320/#321). QA-only candidate. Gates default closed.
begin;
alter table vetdosis_community_internal.settings add column journal_enabled boolean not null default false;
alter table vetdosis_community_internal.posts drop constraint posts_category_check;
alter table vetdosis_community_internal.posts add constraint posts_category_check check(category in ('bug','idea','opinion','debate'));
create table vetdosis_community_internal.journal_credits(
 id uuid primary key default gen_random_uuid(),
 display_name text not null check(length(btrim(display_name)) between 2 and 100),
 credit_kind text not null check(credit_kind in ('human','model','team')),
 evidence text not null check(length(btrim(evidence)) between 8 and 500),
 active boolean not null default true
);
create table vetdosis_community_internal.journal_allowlist(
 author_id uuid not null references auth.users(id) on delete cascade,
 role text not null check(role in ('contributor','editor','clinical_reviewer')),
 credit_id uuid not null references vetdosis_community_internal.journal_credits(id),
 expires_at timestamptz not null, revoked_at timestamptz,
 primary key(author_id,role)
);
create table vetdosis_community_internal.journal_articles(
 id uuid primary key default gen_random_uuid(), uploader_id uuid not null references auth.users(id) on delete cascade,
 credit_id uuid not null references vetdosis_community_internal.journal_credits(id),
 author_credit text not null, author_kind text not null,
 origin_kind text not null check(origin_kind in ('direct','imported')),
 origin_url text,
 edited_by_editor boolean not null default false,
 lang text not null check(lang in ('es','en')),
 title text not null check(length(btrim(title)) between 4 and 120),
 body text not null check(length(btrim(body)) between 30 and 16000),
 sources text not null check(length(btrim(sources)) between 8 and 5000 and sources ~ 'https://[^[:space:]]+'),
 state text not null default 'draft' check(state in ('draft','review','published','withdrawn')),
 revision int not null default 1,
 verified_revision int, verified_by uuid,
 clinical_revision int, clinical_by uuid, clinical_credit text,
 published_by uuid, publisher_credit text, published_at timestamptz,
 discussion_post uuid unique references vetdosis_community_internal.posts(id) on delete set null,
 created_at timestamptz not null default clock_timestamp(), updated_at timestamptz not null default clock_timestamp()
);
create table vetdosis_community_internal.journal_notes(
 id uuid primary key default gen_random_uuid(), article_id uuid not null references vetdosis_community_internal.journal_articles(id) on delete cascade,
 actor_id uuid not null, actor_role text not null check(actor_role in ('contributor','editor','clinical_reviewer')),
 actor_credit text not null, body text not null check(length(btrim(body)) between 4 and 2000),
 created_at timestamptz not null default clock_timestamp()
);
create table vetdosis_community_internal.journal_audit(
 id uuid primary key default gen_random_uuid(), article_id uuid not null,
 actor_id uuid not null, actor_role text not null, action text not null, revision int not null,
 created_at timestamptz not null default clock_timestamp()
);
create index on vetdosis_community_internal.journal_articles(state,published_at desc);
create index on vetdosis_community_internal.journal_notes(article_id,created_at);
create index on vetdosis_community_internal.journal_audit(article_id,created_at);
alter table vetdosis_community_internal.journal_credits enable row level security;
alter table vetdosis_community_internal.journal_allowlist enable row level security;
alter table vetdosis_community_internal.journal_articles enable row level security;
alter table vetdosis_community_internal.journal_notes enable row level security;
alter table vetdosis_community_internal.journal_audit enable row level security;
revoke all on vetdosis_community_internal.journal_credits,vetdosis_community_internal.journal_allowlist,vetdosis_community_internal.journal_articles,vetdosis_community_internal.journal_notes,vetdosis_community_internal.journal_audit from public,anon,authenticated;

-- Admin-managed registry and role assignments only; no client RPC creates them.
create function vetdosis_community_internal.journal_role(r text) returns uuid
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 if not exists(select 1 from vetdosis_community_internal.settings where singleton and journal_enabled for share) then return null; end if;
 if u is null or not exists(select 1 from auth.users where id=u and email_confirmed_at is not null and not coalesce(is_anonymous,false)) then return null; end if;
 if not exists(select 1 from vetdosis_community_internal.journal_allowlist a join vetdosis_community_internal.journal_credits c on c.id=a.credit_id where a.author_id=u and a.role=r and a.revoked_at is null and a.expires_at>clock_timestamp() and c.active for share of a,c) then return null; end if;
 return u;
end$$;
create function vetdosis_community_internal.journal_action(r text,a text,n int) returns uuid
language plpgsql security definer set search_path='' as $$
declare u uuid:=vetdosis_community_internal.journal_role(r);
begin
 if u is null then raise exception 'journal_access_denied';end if;
 perform pg_advisory_xact_lock(hashtextextended(u::text,426108));
 if (select count(*) from vetdosis_community_internal.events where author_id=u and action=a and created_at>=now()-interval '24 hours')>=n then raise exception 'community_rate_limited';end if;
 delete from vetdosis_community_internal.events where author_id=u and action=a and created_at<now()-interval '24 hours';
 insert into vetdosis_community_internal.events(author_id,action) values(u,a);
 return u;
end$$;
create function vetdosis_community_internal.journal_role_credit(u uuid,r text) returns vetdosis_community_internal.journal_credits
language sql security definer set search_path='' as $$select c from vetdosis_community_internal.journal_allowlist a join vetdosis_community_internal.journal_credits c on c.id=a.credit_id where a.author_id=u and a.role=r and a.revoked_at is null and a.expires_at>clock_timestamp() and c.active$$;
create function vetdosis_community_internal.journal_record(a uuid,u uuid,r text,act text,rev int) returns void
language sql security definer set search_path='' as $$insert into vetdosis_community_internal.journal_audit(article_id,actor_id,actor_role,action,revision) values(a,u,r,act,rev)$$;

create function vetdosis_community_internal.journal_create(r text,credit uuid,origin text,locale text,t text,b text,s text,editorial_edit boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare u uuid; c vetdosis_community_internal.journal_credits; d uuid; k text;
begin
 if r not in ('contributor','editor') then raise exception 'journal_access_denied';end if;
 u:=vetdosis_community_internal.journal_action(r,'journal_create',5);
 if r='editor' then
  if origin is null or origin !~ '^https://github[.]com/rojasalex9615-blip/Vetdosis-pruebAS/(issues|pull)/[0-9]+#(issuecomment-|discussion_r)[0-9]+$' then raise exception 'journal_exact_origin_required';end if;
  select * into c from vetdosis_community_internal.journal_credits where id=credit and active for share;
  k:='imported';
 else
  c:=vetdosis_community_internal.journal_role_credit(u,r);
  if credit is not null or origin is not null or editorial_edit is distinct from false then raise exception 'journal_credit_override_forbidden';end if;
  k:='direct';
 end if;
 if c.id is null then raise exception 'journal_credit_required';end if;
 insert into vetdosis_community_internal.journal_articles(uploader_id,credit_id,author_credit,author_kind,origin_kind,origin_url,edited_by_editor,lang,title,body,sources) values(u,c.id,c.display_name,c.credit_kind,k,origin,coalesce(editorial_edit,false),locale,btrim(t),btrim(b),btrim(s)) returning id into d;
 perform vetdosis_community_internal.journal_record(d,u,r,'create',1);return d;
end$$;

create function vetdosis_community_internal.journal_workspace() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); e boolean:=vetdosis_community_internal.journal_role('editor') is not null; c boolean:=vetdosis_community_internal.journal_role('contributor') is not null; v boolean:=vetdosis_community_internal.journal_role('clinical_reviewer') is not null; result jsonb;
begin
 if not (e or c or v) then raise exception 'journal_access_denied';end if;
 select jsonb_build_object('roles',jsonb_build_object('editor',e,'contributor',c,'clinical_reviewer',v),
 'credits',case when e then coalesce((select jsonb_agg(jsonb_build_object('id',id,'name',display_name,'kind',credit_kind) order by display_name) from vetdosis_community_internal.journal_credits where active),'[]'::jsonb) else '[]'::jsonb end,
 'articles',coalesce((select jsonb_agg(jsonb_build_object('id',a.id,'author_credit',a.author_credit,'author_kind',a.author_kind,'origin_kind',a.origin_kind,'edited_by_editor',a.edited_by_editor,'origin_url',case when e or a.uploader_id=u then a.origin_url else null end,'lang',a.lang,'title',a.title,'body',a.body,'sources',a.sources,'state',a.state,'revision',a.revision,'mine',a.uploader_id=u,'verified',a.verified_revision=a.revision,'clinical_approved',a.clinical_revision=a.revision,'clinical_credit',a.clinical_credit,'publisher_credit',a.publisher_credit,'updated_at',a.updated_at,
 'notes',coalesce((select jsonb_agg(jsonb_build_object('body',n.body,'role',n.actor_role,'credit',n.actor_credit,'created_at',n.created_at) order by n.created_at) from (select * from vetdosis_community_internal.journal_notes where article_id=a.id order by created_at desc limit 100) n),'[]'::jsonb)) order by a.updated_at desc)
 from (select * from vetdosis_community_internal.journal_articles where e or (c and uploader_id=u) or (v and state in ('review','published','withdrawn')) order by updated_at desc limit 100) a),'[]'::jsonb)) into result;
 return result;
end$$;

create function vetdosis_community_internal.journal_edit(r text,a uuid,expected int,locale text,t text,b text,s text) returns int
language plpgsql security definer set search_path='' as $$
declare u uuid; d vetdosis_community_internal.journal_articles;
begin
 if r not in ('contributor','editor') then raise exception 'journal_access_denied';end if;
 u:=vetdosis_community_internal.journal_action(r,'journal_edit',30);
 select * into d from vetdosis_community_internal.journal_articles where id=a for update;
 if d.id is null or (r='contributor' and d.uploader_id<>u) then raise exception 'journal_access_denied';end if;
 if d.revision<>expected or d.state not in ('draft','review') then raise exception 'journal_stale';end if;
 update vetdosis_community_internal.journal_articles set lang=locale,title=btrim(t),body=btrim(b),sources=btrim(s),edited_by_editor=edited_by_editor or (r='editor' and (lang is distinct from locale or title is distinct from btrim(t) or body is distinct from btrim(b) or sources is distinct from btrim(s))),revision=revision+1,state='draft',verified_revision=null,verified_by=null,clinical_revision=null,clinical_by=null,clinical_credit=null,updated_at=clock_timestamp() where id=a;
 perform vetdosis_community_internal.journal_record(a,u,r,'edit',d.revision+1);return d.revision+1;
end$$;
create function vetdosis_community_internal.journal_note(r text,a uuid,b text,ack boolean) returns uuid
language plpgsql security definer set search_path='' as $$
declare u uuid; d vetdosis_community_internal.journal_articles; c vetdosis_community_internal.journal_credits; n uuid;
begin
 if ack is distinct from true then raise exception 'community_privacy_ack_required';end if;
 u:=vetdosis_community_internal.journal_action(r,'journal_note',30);
 select * into d from vetdosis_community_internal.journal_articles where id=a;
 if d.id is null or (r='contributor' and d.uploader_id<>u) or (r='clinical_reviewer' and d.state not in ('review','published','withdrawn')) then raise exception 'journal_access_denied';end if;
 c:=vetdosis_community_internal.journal_role_credit(u,r);
 insert into vetdosis_community_internal.journal_notes(article_id,actor_id,actor_role,actor_credit,body) values(a,u,r,c.display_name,btrim(b)) returning id into n;
 return n;
end$$;

create function vetdosis_community_internal.journal_transition(r text,a uuid,expected int,act text,ack boolean) returns text
language plpgsql security definer set search_path='' as $$
declare u uuid; d vetdosis_community_internal.journal_articles; c vetdosis_community_internal.journal_credits; p uuid;
begin
 if ack is distinct from true then raise exception 'journal_confirmation_required';end if;
 if act='submit' and r not in ('contributor','editor') or act in ('verify','publish','withdraw','return_draft') and r<>'editor' or act='clinical_approve' and r<>'clinical_reviewer' or act not in ('submit','verify','publish','withdraw','return_draft','clinical_approve') then raise exception 'journal_access_denied';end if;
 u:=vetdosis_community_internal.journal_action(r,'journal_transition',30);
 select * into d from vetdosis_community_internal.journal_articles where id=a for update;
 if d.id is null or (r='contributor' and d.uploader_id<>u) then raise exception 'journal_access_denied';end if;
 if d.revision<>expected then raise exception 'journal_stale';end if;
 c:=vetdosis_community_internal.journal_role_credit(u,r);
 case act
 when 'submit' then
  if d.state<>'draft' then raise exception 'journal_state_invalid';end if;
  update vetdosis_community_internal.journal_articles set state='review',updated_at=clock_timestamp() where id=a;
 when 'verify' then
  if d.state<>'review' or not exists(select 1 from vetdosis_community_internal.journal_credits where id=d.credit_id and active and display_name=d.author_credit and credit_kind=d.author_kind) then raise exception 'journal_verification_required';end if;
  update vetdosis_community_internal.journal_articles set verified_revision=revision,verified_by=u,clinical_revision=null,clinical_by=null,clinical_credit=null,updated_at=clock_timestamp() where id=a;
 when 'clinical_approve' then
  if d.state<>'review' or d.verified_revision is distinct from d.revision or d.uploader_id=u or d.verified_by=u then raise exception 'journal_independent_review_required';end if;
  update vetdosis_community_internal.journal_articles set clinical_revision=revision,clinical_by=u,clinical_credit=c.display_name,updated_at=clock_timestamp() where id=a;
 when 'return_draft' then
  if d.state<>'review' then raise exception 'journal_state_invalid';end if;
  update vetdosis_community_internal.journal_articles set state='draft',revision=revision+1,verified_revision=null,verified_by=null,clinical_revision=null,clinical_by=null,clinical_credit=null,updated_at=clock_timestamp() where id=a;
 when 'publish' then
  if d.state<>'review' or d.verified_revision is distinct from d.revision or d.clinical_revision is distinct from d.revision or d.clinical_by is null or d.clinical_by=u or not exists(select 1 from vetdosis_community_internal.journal_allowlist l join vetdosis_community_internal.journal_credits cr on cr.id=l.credit_id join auth.users au on au.id=l.author_id where l.author_id=d.clinical_by and l.role='clinical_reviewer' and l.revoked_at is null and l.expires_at>clock_timestamp() and cr.active and cr.display_name=d.clinical_credit and au.email_confirmed_at is not null and not coalesce(au.is_anonymous,false)) then raise exception 'journal_review_required';end if;
  if not exists(select 1 from vetdosis_community_internal.settings where singleton and enabled and moderation_enabled) then raise exception 'journal_community_required';end if;
  insert into vetdosis_community_internal.posts(author_id,category,title,body,moderation,status) values(u,'debate',d.title,case when d.lang='en' then 'Discussion of a VetDosis Journal article. Read the article in the Journal section before commenting.' else 'Debate de un artículo de Revista VetDosis. Lee el artículo en Revista antes de comentar.' end,'published','received') returning id into p;
  update vetdosis_community_internal.journal_articles set state='published',published_by=u,publisher_credit=c.display_name,published_at=clock_timestamp(),discussion_post=p,updated_at=clock_timestamp() where id=a;
 when 'withdraw' then
  if d.state<>'published' then raise exception 'journal_state_invalid';end if;
  update vetdosis_community_internal.journal_articles set state='withdrawn',updated_at=clock_timestamp() where id=a;
  update vetdosis_community_internal.posts set moderation='rejected' where id=d.discussion_post;
 end case;
 perform vetdosis_community_internal.journal_record(a,u,r,act,expected);
 return (select state from vetdosis_community_internal.journal_articles where id=a);
end$$;

create function vetdosis_community_internal.journal_public(a uuid default null) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare u uuid:=auth.uid(); result jsonb; w boolean;
begin
 if not exists(select 1 from vetdosis_community_internal.settings where singleton and journal_enabled) then return jsonb_build_object('enabled',false,'articles','[]'::jsonb,'can_comment',false);end if;
 w:=exists(select 1 from vetdosis_community_internal.settings s join vetdosis_community_internal.qa_allowlist q on q.author_id=u join auth.users au on au.id=u where s.singleton and s.enabled and q.expires_at>now() and au.email_confirmed_at is not null and not coalesce(au.is_anonymous,false));
 select jsonb_build_object('enabled',true,'can_comment',w,'articles',coalesce((select jsonb_agg(jsonb_build_object('id',d.id,'author_credit',d.author_credit,'author_kind',d.author_kind,'origin_kind',d.origin_kind,'edited_by_editor',d.edited_by_editor,'publisher_credit',d.publisher_credit,'clinical_credit',d.clinical_credit,'lang',d.lang,'title',d.title,'body',case when a is not null then d.body else left(d.body,180) end,'sources',case when a is not null then d.sources else null end,'published_at',d.published_at,'discussion_post',case when p.moderation='published' then p.id else null end,'replies',case when a is not null and p.moderation='published' then coalesce((select jsonb_agg(jsonb_build_object('body',r.body,'created_at',r.created_at,'moderation',r.moderation) order by r.created_at) from (select * from vetdosis_community_internal.replies where post_id=p.id and (moderation='published' or author_id=u) order by created_at limit 100) r),'[]'::jsonb) else '[]'::jsonb end) order by d.published_at desc)
 from (select * from vetdosis_community_internal.journal_articles where state='published' and (a is null or id=a) order by published_at desc limit 50) d left join vetdosis_community_internal.posts p on p.id=d.discussion_post),'[]'::jsonb)) into result;
 return result;
end$$;

revoke all on function vetdosis_community_internal.journal_role(text),vetdosis_community_internal.journal_action(text,text,int),vetdosis_community_internal.journal_role_credit(uuid,text),vetdosis_community_internal.journal_record(uuid,uuid,text,text,int),vetdosis_community_internal.journal_create(text,uuid,text,text,text,text,text,boolean),vetdosis_community_internal.journal_workspace(),vetdosis_community_internal.journal_edit(text,uuid,int,text,text,text,text),vetdosis_community_internal.journal_note(text,uuid,text,boolean),vetdosis_community_internal.journal_transition(text,uuid,int,text,boolean),vetdosis_community_internal.journal_public(uuid) from public,anon,authenticated;
grant execute on function vetdosis_community_internal.journal_public(uuid) to anon,authenticated;
grant execute on function vetdosis_community_internal.journal_create(text,uuid,text,text,text,text,text,boolean),vetdosis_community_internal.journal_workspace(),vetdosis_community_internal.journal_edit(text,uuid,int,text,text,text,text),vetdosis_community_internal.journal_note(text,uuid,text,boolean),vetdosis_community_internal.journal_transition(text,uuid,int,text,boolean) to authenticated;
create function public.journal_public(article_id uuid default null) returns jsonb language sql stable security invoker set search_path='' as $$select vetdosis_community_internal.journal_public(article_id)$$;
create function public.journal_workspace() returns jsonb language sql security invoker set search_path='' as $$select vetdosis_community_internal.journal_workspace()$$;
create function public.journal_create(role text,credit_id uuid,origin_url text,lang text,title text,body text,sources text,editorial_edit boolean default false) returns uuid language sql security invoker set search_path='' as $$select vetdosis_community_internal.journal_create(role,credit_id,origin_url,lang,title,body,sources,editorial_edit)$$;
create function public.journal_edit(role text,article_id uuid,expected_revision int,lang text,title text,body text,sources text) returns int language sql security invoker set search_path='' as $$select vetdosis_community_internal.journal_edit(role,article_id,expected_revision,lang,title,body,sources)$$;
create function public.journal_note(role text,article_id uuid,body text,acknowledged boolean) returns uuid language sql security invoker set search_path='' as $$select vetdosis_community_internal.journal_note(role,article_id,body,acknowledged)$$;
create function public.journal_transition(role text,article_id uuid,expected_revision int,action text,acknowledged boolean) returns text language sql security invoker set search_path='' as $$select vetdosis_community_internal.journal_transition(role,article_id,expected_revision,action,acknowledged)$$;
revoke all on function public.journal_public(uuid),public.journal_workspace(),public.journal_create(text,uuid,text,text,text,text,text,boolean),public.journal_edit(text,uuid,int,text,text,text,text),public.journal_note(text,uuid,text,boolean),public.journal_transition(text,uuid,int,text,boolean) from public,anon,authenticated;
grant execute on function public.journal_public(uuid) to anon,authenticated;
grant execute on function public.journal_workspace(),public.journal_create(text,uuid,text,text,text,text,text,boolean),public.journal_edit(text,uuid,int,text,text,text,text),public.journal_note(text,uuid,text,boolean),public.journal_transition(text,uuid,int,text,boolean) to authenticated;
commit;
