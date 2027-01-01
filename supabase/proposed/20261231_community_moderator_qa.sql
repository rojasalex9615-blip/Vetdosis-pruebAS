-- Depends on 20261231_community_feedback_qa.sql. Install disabled in Pruebas only after review.
begin;
alter table vetdosis_community_internal.settings add column moderation_enabled boolean not null default false;
create table vetdosis_community_internal.moderator_allowlist(
 author_id uuid primary key references auth.users(id) on delete cascade,
 expires_at timestamptz not null,
 revoked_at timestamptz
);
create table vetdosis_community_internal.moderation_audit(
 id uuid primary key default gen_random_uuid(),
 actor_id uuid not null, -- retained internal audit identifier, no user account data queried or exposed
 target_kind text not null check(target_kind in ('post','reply')),
 target_id uuid not null,
 old_moderation text not null, new_moderation text not null,
 old_status text, new_status text,
 reason text not null check(reason in ('reviewed','privacy','spam','irrelevant','other')),
 created_at timestamptz not null default clock_timestamp()
);
create index on vetdosis_community_internal.moderation_audit(actor_id,created_at);
create index on vetdosis_community_internal.moderation_audit(target_kind,target_id,created_at);
alter table vetdosis_community_internal.moderator_allowlist enable row level security;
alter table vetdosis_community_internal.moderation_audit enable row level security;
revoke all on vetdosis_community_internal.moderator_allowlist,vetdosis_community_internal.moderation_audit from public,anon,authenticated;
create function vetdosis_community_internal.moderator_authorize() returns uuid
language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();
begin
 -- Lock gate/allowlist rows so revocation or disable cannot race a moderation transaction.
 if not exists(select 1 from vetdosis_community_internal.settings where singleton and enabled and moderation_enabled for share)
 then raise exception 'community_moderation_disabled'; end if;
 if u is null or not exists(select 1 from auth.users where id=u and email_confirmed_at is not null and not coalesce(is_anonymous,false)) then raise exception 'community_moderator_required'; end if;
 if not exists(select 1 from vetdosis_community_internal.moderator_allowlist where author_id=u and revoked_at is null and expires_at>clock_timestamp() for share)
 then raise exception 'community_moderator_required'; end if;
 return u;
end$$;
create function vetdosis_community_internal.moderation_queue() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid; result jsonb;
begin
 u:=vetdosis_community_internal.moderator_authorize();
 -- Queue includes unreviewed and recently reviewed content, with no account IDs or account metadata.
 -- Pending first, bounded. Reply moderation independent of post moderation.
 select jsonb_build_object('authorized',true,
 'posts',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'category',p.category,'title',p.title,'body',p.body,'moderation',p.moderation,'status',p.status,'created_at',p.created_at) order by (p.moderation='pending') desc,p.created_at desc) from (select * from vetdosis_community_internal.posts order by (moderation='pending') desc,created_at desc limit 100) p),'[]'::jsonb),
 'replies',coalesce((select jsonb_agg(jsonb_build_object('id',r.id,'post_id',r.post_id,'post_title',p.title,'post_moderation',p.moderation,'body',r.body,'moderation',r.moderation,'created_at',r.created_at) order by (r.moderation='pending') desc,r.created_at desc) from (select * from vetdosis_community_internal.replies order by (moderation='pending') desc,created_at desc limit 100) r join vetdosis_community_internal.posts p on p.id=r.post_id),'[]'::jsonb),
 'pending_posts',(select count(*) from vetdosis_community_internal.posts where moderation='pending'),
 'pending_replies',(select count(*) from vetdosis_community_internal.replies where moderation='pending')) into result;
 return result;
end$$;
create function vetdosis_community_internal.moderate(k text,target uuid,expected_m text,expected_s text,new_m text,new_s text,why text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid; old_m text; old_s text; parent uuid; parent_m text;
begin
 u:=vetdosis_community_internal.moderator_authorize();
 if k is null or k not in ('post','reply') or expected_m is null or expected_m not in ('pending','published','rejected') or new_m is null or new_m not in ('pending','published','rejected') or why is null or why not in ('reviewed','privacy','spam','irrelevant','other') or target is null then raise exception 'community_moderation_invalid'; end if;
 if new_m='rejected' and new_m is distinct from expected_m and why='reviewed' then raise exception 'community_rejection_reason_required'; end if;
 if k='post' then
  if expected_s is null or expected_s not in ('received','review','resolved') or new_s is null or new_s not in ('received','review','resolved') then raise exception 'community_moderation_invalid'; end if;
  select moderation,status into old_m,old_s from vetdosis_community_internal.posts where id=target for update;
 else
  if expected_s is not null or new_s is not null then raise exception 'community_moderation_invalid'; end if;
  select post_id into parent from vetdosis_community_internal.replies where id=target;
  select moderation into parent_m from vetdosis_community_internal.posts where id=parent for share;
  if new_m='published' and parent_m is distinct from 'published' then raise exception 'community_parent_not_published'; end if;
  select moderation into old_m from vetdosis_community_internal.replies where id=target for update;
 end if;
 if old_m is null then raise exception 'community_target_missing'; end if;
 if old_m is distinct from expected_m or old_s is distinct from expected_s then raise exception 'community_moderation_stale'; end if;
 if new_m is not distinct from old_m and new_s is not distinct from old_s then return jsonb_build_object('changed',false); end if;
 if k='post' then update vetdosis_community_internal.posts set moderation=new_m,status=new_s where id=target;
 else update vetdosis_community_internal.replies set moderation=new_m where id=target; end if;
 insert into vetdosis_community_internal.moderation_audit(actor_id,target_kind,target_id,old_moderation,new_moderation,old_status,new_status,reason)
 values(u,k,target,old_m,new_m,old_s,new_s,why);
 return jsonb_build_object('changed',true,'moderation',new_m,'status',new_s);
end$$;
revoke all on function vetdosis_community_internal.moderator_authorize(),vetdosis_community_internal.moderation_queue(),vetdosis_community_internal.moderate(text,uuid,text,text,text,text,text) from public,anon,authenticated;
grant execute on function vetdosis_community_internal.moderation_queue(),vetdosis_community_internal.moderate(text,uuid,text,text,text,text,text) to authenticated;
create function public.community_moderation_queue() returns jsonb language sql security invoker set search_path='' as $$select vetdosis_community_internal.moderation_queue()$$;
create function public.community_moderate(kind text,target_id uuid,expected_moderation text,expected_status text,new_moderation text,new_status text,reason text) returns jsonb language sql security invoker set search_path='' as $$select vetdosis_community_internal.moderate(kind,target_id,expected_moderation,expected_status,new_moderation,new_status,reason)$$;
revoke all on function public.community_moderation_queue(),public.community_moderate(text,uuid,text,text,text,text,text) from public,anon,authenticated;
grant execute on function public.community_moderation_queue(),public.community_moderate(text,uuid,text,text,text,text,text) to authenticated;
commit;
