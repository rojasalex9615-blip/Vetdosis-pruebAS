-- QA proposal only: permit a short, individually allowlisted synthetic account
-- while ordinary product collection remains OFF. No insertion/activation here.
begin;
create table private.product_usage_qa_access (
  user_id uuid primary key references auth.users(id) on delete cascade,
  enabled boolean not null default false,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  notice_version text not null check (notice_version like 'qa-telemetry-%'),
  notice_content text not null check (length(notice_content) between 1 and 4000),
  notice_hash text not null check (notice_hash = pg_catalog.encode(
    pg_catalog.sha256(pg_catalog.convert_to(notice_content,'UTF8')),'hex')),
  check (expires_at <= created_at + interval '2 hours')
);
alter table private.product_usage_qa_access enable row level security;
revoke all on private.product_usage_qa_access from public,anon,authenticated;

-- Only existing, published global notice or a separate QA-only notice for an
-- explicitly classified test account. QA notice is NOT a public beta notice.
create function private.product_usage_effective_notice(p_subject uuid)
returns table(notice_version text,notice_hash text,notice_content text)
language sql stable security definer set search_path='' as $$
  select p.notice_version,p.notice_hash,n.content
  from private.product_usage_policy p
  join private.beta_privacy_notices n
    on n.published and n.version=p.notice_version and n.content_hash=p.notice_hash
  where p.singleton and p.enabled
    and p_subject is not null
    and n.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(n.content,'UTF8')),'hex')
  union all
  select q.notice_version,q.notice_hash,q.notice_content
  from private.product_usage_policy p
  join private.product_usage_qa_access q on q.user_id=p_subject
  join private.product_usage_account_class c on c.user_id=q.user_id and c.class='test'
  where p.singleton and not p.enabled and q.enabled
    and q.created_at<=now() and q.expires_at>now()
    and q.notice_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(q.notice_content,'UTF8')),'hex')
$$;
revoke all on function private.product_usage_effective_notice(uuid) from public,anon,authenticated;

-- Lock the global policy and QA grant/classification before accepting writes.
-- Revocation/closure therefore serializes with in-flight writes.
create function private.product_usage_lock_effective_notice(p_subject uuid)
returns table(notice_version text,notice_hash text,notice_content text)
language plpgsql security definer set search_path='' as $$
begin
  perform 1 from private.product_usage_policy p where p.singleton for share;
  perform 1 from private.product_usage_qa_access q where q.user_id=p_subject for share;
  perform 1 from private.product_usage_account_class c where c.user_id=p_subject for share;
  return query select e.notice_version,e.notice_hash,e.notice_content
    from private.product_usage_effective_notice(p_subject) e;
end $$;
revoke all on function private.product_usage_lock_effective_notice(uuid) from public,anon,authenticated;

create or replace function public.product_usage_status()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare
  pol record;
  accepted boolean;
  notice_text text;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  select * into pol from private.product_usage_effective_notice(auth.uid());
  if not found then return jsonb_build_object('available',false,'granted',false); end if;
  if exists(select 1 from private.platform_admins a where a.user_id=auth.uid() and a.enabled)
    then return jsonb_build_object('available',false,'granted',false); end if;
  notice_text := pol.notice_content;
  select exists(select 1 from private.product_usage_consent c where c.user_id=auth.uid()
    and c.granted and c.notice_version=pol.notice_version and c.notice_hash=pol.notice_hash)
    into accepted;
  return jsonb_build_object('available',true,'granted',accepted,
    'notice_version',pol.notice_version,'notice_hash',pol.notice_hash,
    'notice_content',notice_text);
end $$;

create or replace function public.product_usage_set_consent(
  p_granted boolean,p_notice_version text,p_notice_hash text
)
returns boolean language plpgsql security definer set search_path=''
as $$
declare
  subject uuid := auth.uid();
  pol record;
begin
  if subject is null then raise exception 'authentication_required'; end if;
  if p_granted is null then raise exception 'consent_choice_required'; end if;
  if not p_granted then
    -- Refusal stays possible even after closure. Do not create a consent
    -- record for an account that has never been eligible for analytics.
    -- Take the same policy/QA locks as opt-in before deciding eligibility.
    perform 1 from private.product_usage_lock_effective_notice(subject);
    if found and not exists(select 1 from private.platform_admins
      where user_id=subject and enabled) then
      insert into private.product_usage_consent(user_id,granted) values(subject,false)
        on conflict(user_id) do update set granted=false, notice_version=null,
          notice_hash=null, recorded_at=now();
    else
      -- Existing consent must still be revocable when the grant expires,
      -- the policy is disabled, or the account no longer qualifies.
      update private.product_usage_consent set granted=false,notice_version=null,
        notice_hash=null,recorded_at=now() where user_id=subject;
    end if;
    delete from private.product_usage_daily where user_id=subject;
    return false;
  end if;
  select * into pol from private.product_usage_lock_effective_notice(subject) e
    where e.notice_version=p_notice_version and e.notice_hash=p_notice_hash;
  if not found then return false; end if;
  if exists(select 1 from private.platform_admins where user_id=subject and enabled)
    then return false; end if;
  -- Lock current consent before deleting rows from an older notice.
  perform 1 from private.product_usage_consent c where c.user_id=subject for update;
  if exists(select 1 from private.product_usage_consent c where c.user_id=subject
    and (c.notice_version is distinct from pol.notice_version or
         c.notice_hash is distinct from pol.notice_hash)) then
    delete from private.product_usage_daily where user_id=subject;
  end if;
  insert into private.product_usage_consent(user_id,granted,notice_version,notice_hash)
    values(subject,true,pol.notice_version,pol.notice_hash)
    on conflict(user_id) do update set granted=true,notice_version=excluded.notice_version,
      notice_hash=excluded.notice_hash,recorded_at=now();
  return true;
end $$;

create or replace function public.product_usage_record(p_module text,p_platform text)
returns boolean language plpgsql security definer set search_path=''
as $$
declare
  subject uuid := auth.uid();
  pol record;
begin
  if subject is null then return false; end if;
  if p_module is null or p_platform is null or p_module not in (
    'app_open','catalog','calculator','assistant','patients','agenda','hospital',
    'inventory','cash','group_i','emergency','rcp','anesthesia','toxicology',
    'production','exotics','scanner'
  ) or p_platform not in ('android','ios','web','other') then return false; end if;
  if exists(select 1 from private.platform_admins where user_id=subject and enabled)
    then return false; end if;
  select * into pol from private.product_usage_lock_effective_notice(subject);
  if not found then return false; end if;
  -- Serialize with opt-out so a concurrent write cannot recreate a deleted row.
  perform 1 from private.product_usage_consent c where c.user_id=subject and c.granted
    and c.notice_version=pol.notice_version and c.notice_hash=pol.notice_hash for share;
  if not found then return false; end if;
  insert into private.product_usage_daily(user_id,day,module,platform)
    values(subject,(now() at time zone 'UTC')::date,p_module,p_platform)
    on conflict do nothing;
  return true;
end $$;

create or replace function public.product_usage_record_lifecycle(
  p_kind text,p_platform text,p_instance uuid,p_session uuid,p_event uuid
) returns boolean language plpgsql security definer set search_path='' as $$
declare
  subject uuid := auth.uid();
  today date := (now() at time zone 'UTC')::date;
  pol record;
  receipt private.product_usage_receipts;
begin
  if subject is null or p_instance is null or p_event is null
    or p_kind is null or p_kind not in ('first_open','session_start')
    or p_platform is null or p_platform not in ('android','ios','web','other')
    or (p_kind='first_open' and p_session is not null)
    or (p_kind='session_start' and p_session is null)
    then return false; end if;
  if exists(select 1 from private.platform_admins a where a.user_id=subject and a.enabled)
    then return false; end if;
  select * into pol from private.product_usage_lock_effective_notice(subject);
  if not found then return false; end if;
  -- Serializes lifecycle receipts and withdrawal/regrant for the account.
  perform 1 from private.product_usage_consent c where c.user_id=subject and c.granted
    and c.notice_version=pol.notice_version and c.notice_hash=pol.notice_hash for update;
  if not found then return false; end if;
  select * into receipt from private.product_usage_receipts r
    where r.user_id=subject and r.event_id=p_event;
  if found then
    return receipt.kind=p_kind and receipt.instance_id=p_instance
      and receipt.session_id is not distinct from p_session
      and exists(select 1 from private.product_usage_instances i where i.user_id=subject
        and i.instance_id=p_instance and i.platform=p_platform);
  end if;
  -- Bounds protect storage even if an authenticated client fabricates IDs.
  if (select count(*) from private.product_usage_receipts r where r.user_id=subject and r.day=today)>=200
    then return false; end if;
  if p_kind='first_open' and not exists(select 1 from private.product_usage_instances i
    where i.user_id=subject and i.instance_id=p_instance)
    and (select count(*) from private.product_usage_instances i where i.user_id=subject and i.first_day=today)>=10
    then return false; end if;
  if p_kind='session_start' and not exists(select 1 from private.product_usage_sessions s
    where s.user_id=subject and s.instance_id=p_instance and s.session_id=p_session)
    and (select count(*) from private.product_usage_sessions s where s.user_id=subject and s.day=today)>=96
    then return false; end if;
  if p_kind='first_open' then
    insert into private.product_usage_instances(user_id,instance_id,platform,first_day,last_day)
      values(subject,p_instance,p_platform,today,today)
      on conflict(user_id,instance_id) do nothing;
  end if;
  if not exists(select 1 from private.product_usage_instances i where i.user_id=subject
    and i.instance_id=p_instance and i.platform=p_platform) then return false; end if;
  update private.product_usage_instances i set last_day=greatest(i.last_day,today)
    where i.user_id=subject and i.instance_id=p_instance;
  if p_kind='session_start' then
    insert into private.product_usage_sessions values(subject,p_instance,p_session,today)
      on conflict do nothing;
    insert into private.product_usage_cohort values(subject,today) on conflict do nothing;
  end if;
  insert into private.product_usage_receipts values(subject,p_instance,p_event,p_session,p_kind,today);
  return true;
end $$;
commit;
