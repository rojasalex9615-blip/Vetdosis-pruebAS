-- PROPOSAL ONLY, after product_usage_analytics_20261221.sql.
-- No migration or automatic configuration. Pseudonymous, account-scoped
-- observations; neither physical installations nor hardware verification.
begin;
create table private.product_usage_account_class (
  user_id uuid primary key references auth.users(id) on delete cascade,
  class text not null check(class in ('external','test','internal'))
);
create table private.product_usage_instances (
  user_id uuid not null references auth.users(id) on delete cascade,
  instance_id uuid not null,
  platform text not null check(platform in ('android','ios','web','other')),
  first_day date,
  last_day date not null,
  primary key(user_id,instance_id)
);
create table private.product_usage_sessions (
  user_id uuid not null,
  instance_id uuid not null,
  session_id uuid not null,
  day date not null,
  primary key(user_id,instance_id,session_id),
  foreign key(user_id,instance_id) references private.product_usage_instances(user_id,instance_id) on delete cascade
);
create table private.product_usage_receipts (
  user_id uuid not null,
  instance_id uuid not null,
  event_id uuid not null,
  session_id uuid,
  kind text not null check(kind in ('first_open','session_start')),
  day date not null,
  primary key(user_id,event_id),
  foreign key(user_id,instance_id) references private.product_usage_instances(user_id,instance_id) on delete cascade
);
create index product_usage_receipts_user_day on private.product_usage_receipts(user_id,day);
create index product_usage_sessions_user_day on private.product_usage_sessions(user_id,day);
create table private.product_usage_cohort (
  user_id uuid primary key references auth.users(id) on delete cascade,
  first_day date
);
alter table private.product_usage_account_class enable row level security;
alter table private.product_usage_instances enable row level security;
alter table private.product_usage_sessions enable row level security;
alter table private.product_usage_receipts enable row level security;
alter table private.product_usage_cohort enable row level security;
revoke all on private.product_usage_account_class, private.product_usage_instances,
  private.product_usage_sessions, private.product_usage_receipts, private.product_usage_cohort
  from public,anon,authenticated;

-- Erase lifecycle history atomically whenever that consent cycle ceases.
create function private.product_usage_lifecycle_reset() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if not new.granted or old.notice_version is distinct from new.notice_version
    or old.notice_hash is distinct from new.notice_hash then
    delete from private.product_usage_instances i where i.user_id=new.user_id;
    delete from private.product_usage_cohort c where c.user_id=new.user_id;
  end if;
  return new;
end $$;
create trigger product_usage_lifecycle_reset
  after update on private.product_usage_consent
  for each row execute procedure private.product_usage_lifecycle_reset();
revoke all on function private.product_usage_lifecycle_reset() from public,anon,authenticated;

create function public.product_usage_record_lifecycle(
  p_kind text,p_platform text,p_instance uuid,p_session uuid,p_event uuid
) returns boolean language plpgsql security definer set search_path='' as $$
declare
  subject uuid := auth.uid();
  today date := (now() at time zone 'UTC')::date;
  pol private.product_usage_policy;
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
  select p.* into pol from private.product_usage_policy p where p.singleton and p.enabled
    and exists(select 1 from private.beta_privacy_notices n where n.published
      and n.version=p.notice_version and n.content_hash=p.notice_hash
      and n.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(n.content,'UTF8')),'hex')) for share;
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
revoke all on function public.product_usage_record_lifecycle(text,text,uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.product_usage_record_lifecycle(text,text,uuid,uuid,uuid) to authenticated;

-- Coverage requires explicit external/test/internal classification by the
-- data owner; no inference from email, domain, clinic name or IDs in client.
create function public.platform_product_lifecycle_stats(p_days integer default 30)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
  today date := (now() at time zone 'UTC')::date;
  result jsonb;
begin
  perform private.require_platform_admin();
  if p_days is null or p_days not in (7,30,90) then raise exception 'unsupported_usage_window'; end if;
  if not exists(select 1 from private.product_usage_policy p where p.singleton and p.enabled
    and exists(select 1 from private.beta_privacy_notices n where n.published and n.version=p.notice_version
      and n.content_hash=p.notice_hash and n.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(n.content,'UTF8')),'hex')))
    then return jsonb_build_object('available',false); end if;
  with permitted as (
    select c.user_id,coalesce(a.class,'unknown') as class
    from private.product_usage_consent c
    join private.product_usage_policy p on p.singleton and p.enabled and p.notice_version=c.notice_version and p.notice_hash=c.notice_hash
    left join private.product_usage_account_class a on a.user_id=c.user_id
    where c.granted and not exists(select 1 from private.platform_admins d where d.user_id=c.user_id and d.enabled)
  ), strata as (select unnest(array['external','test','internal','unknown']) as class),
  counts as (
    select st.class,
      (select count(*) from permitted p where p.class=st.class) as consented_accounts,
      (select count(distinct d.user_id) from private.product_usage_daily d join permitted p on p.user_id=d.user_id
         where p.class=st.class and d.module='app_open' and d.day=today) as active_1d,
      (select count(distinct d.user_id) from private.product_usage_daily d join permitted p on p.user_id=d.user_id
         where p.class=st.class and d.module='app_open' and d.day between today-6 and today) as active_7d,
      (select count(distinct d.user_id) from private.product_usage_daily d join permitted p on p.user_id=d.user_id
         where p.class=st.class and d.module='app_open' and d.day between today-29 and today) as active_30d,
      (select coalesce(jsonb_agg(jsonb_build_object('module',m.module,'accounts',m.accounts) order by m.accounts desc,m.module),'[]'::jsonb)
       from (select d.module,count(distinct d.user_id) as accounts
         from private.product_usage_daily d join permitted p on p.user_id=d.user_id where p.class=st.class
           and d.day between today-p_days+1 and today and d.module<>'app_open' group by d.module) m) as module_accounts,
      (select count(*) from private.product_usage_instances i join permitted p on p.user_id=i.user_id
         where p.class=st.class and i.first_day between today-p_days+1 and today and i.platform in ('android','ios')) as native_first_observed,
      (select count(*) from private.product_usage_instances i join permitted p on p.user_id=i.user_id
         where p.class=st.class and i.first_day between today-p_days+1 and today and i.platform='web') as web_first_observed,
      (select count(*) from private.product_usage_sessions s join permitted p on p.user_id=s.user_id
         where p.class=st.class and s.day between today-p_days+1 and today) as sessions_observed
    from strata st
  ), retention as (
    select st.class,offsets.n as day_offset,
      count(c.user_id) filter(where c.first_day+n<today) as mature_accounts,
      count(c.user_id) filter(where c.first_day+n<today and exists(
        select 1 from private.product_usage_sessions s where s.user_id=c.user_id and s.day=c.first_day+n
      )) as returned_accounts
    from strata st cross join (values(1),(7),(30)) offsets(n)
    left join permitted p on p.class=st.class
    left join private.product_usage_cohort c on c.user_id=p.user_id and c.first_day between today-p_days+1 and today
    group by st.class,offsets.n
  )
  select jsonb_build_object('available',true,'days',p_days,'timezone','UTC','today_partial',true,
    'installation_verified',false,'classification_requires_owner',true,
    'cohort_basis','first_observed_session_in_current_consent_cycle',
    'counts',(select jsonb_agg(to_jsonb(counts) order by class) from counts),
    'retention',(select jsonb_agg(to_jsonb(retention) order by class,day_offset) from retention),
    'measured_at',now()) into result;
  return result;
end $$;
revoke all on function public.platform_product_lifecycle_stats(integer) from public,anon,authenticated;
grant execute on function public.platform_product_lifecycle_stats(integer) to authenticated;

create or replace function private.product_usage_purge() returns void
language plpgsql security definer set search_path='' as $$
declare cutoff date := (now() at time zone 'UTC')::date-89;
begin
  delete from private.product_usage_daily where day<cutoff;
  delete from private.product_usage_receipts where day<cutoff;
  delete from private.product_usage_sessions where day<cutoff;
  delete from private.product_usage_instances where last_day<cutoff;
  update private.product_usage_instances set first_day=null where first_day<cutoff;
  -- Null marker prevents an old consent cycle being counted as a new cohort.
  update private.product_usage_cohort set first_day=null where first_day<cutoff;
end $$;
revoke all on function private.product_usage_purge() from public,anon,authenticated;
commit;
