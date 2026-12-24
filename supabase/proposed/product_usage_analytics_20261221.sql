-- PROPOSAL ONLY. Not a migration. No collection until notice, opt-in UI,
-- retention maintenance and security tests are reviewed and enabled.
begin;

create table private.product_usage_policy (
  singleton boolean primary key default true check (singleton),
  enabled boolean not null default false,
  notice_version text,
  notice_hash text,
  check (not enabled or (notice_version is not null and notice_hash is not null))
);
insert into private.product_usage_policy(singleton) values(true);

create table private.product_usage_consent (
  user_id uuid primary key references auth.users(id) on delete cascade,
  granted boolean not null,
  notice_version text,
  notice_hash text,
  recorded_at timestamptz not null default now()
);

-- Pseudonymous daily presence, NOT a free-form event log.
-- One row per account/day/module/platform, irrespective of repeated taps.
create table private.product_usage_daily (
  user_id uuid not null references auth.users(id) on delete cascade,
  day date not null,
  module text not null check (module in (
    'app_open','catalog','calculator','assistant','patients','agenda',
    'hospital','inventory','cash','group_i','emergency','rcp','anesthesia',
    'toxicology','production','exotics','scanner'
  )),
  platform text not null check (platform in ('android','ios','web','other')),
  primary key (user_id,day,module,platform)
);
create index product_usage_daily_day on private.product_usage_daily(day);
alter table private.product_usage_policy enable row level security;
alter table private.product_usage_consent enable row level security;
alter table private.product_usage_daily enable row level security;
revoke all on private.product_usage_policy, private.product_usage_consent,
  private.product_usage_daily from public, anon, authenticated;

-- Used by the consent settings UI. Never accepts a user ID.
create function public.product_usage_status()
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare
  pol private.product_usage_policy;
  accepted boolean;
  notice_text text;
begin
  if auth.uid() is null then raise exception 'authentication_required'; end if;
  select p.* into pol from private.product_usage_policy p where p.singleton
    and p.enabled and exists (
      select 1 from private.beta_privacy_notices n where n.published
        and n.version=p.notice_version and n.content_hash=p.notice_hash
        and n.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(n.content,'UTF8')),'hex')
    );
  if not found then return jsonb_build_object('available',false,'granted',false); end if;
  if exists(select 1 from private.platform_admins a where a.user_id=auth.uid() and a.enabled)
    then return jsonb_build_object('available',false,'granted',false); end if;
  select n.content into notice_text from private.beta_privacy_notices n
    where n.version=pol.notice_version and n.content_hash=pol.notice_hash and n.published;
  select exists(select 1 from private.product_usage_consent c where c.user_id=auth.uid()
    and c.granted and c.notice_version=pol.notice_version and c.notice_hash=pol.notice_hash)
    into accepted;
  return jsonb_build_object('available',true,'granted',accepted,
    'notice_version',pol.notice_version,'notice_hash',pol.notice_hash,
    'notice_content',notice_text);
end $$;

-- Opt-in requires the exact reviewed, published notice. Refusal is always
-- possible, does not affect access, and deletes that account's daily rows.
create function public.product_usage_set_consent(
  p_granted boolean,p_notice_version text,p_notice_hash text
)
returns boolean language plpgsql security definer set search_path=''
as $$
declare
  subject uuid := auth.uid();
  pol private.product_usage_policy;
begin
  if subject is null then raise exception 'authentication_required'; end if;
  if p_granted is null then raise exception 'consent_choice_required'; end if;
  if not p_granted then
    insert into private.product_usage_consent(user_id,granted) values(subject,false)
      on conflict(user_id) do update set granted=false, notice_version=null,
        notice_hash=null, recorded_at=now();
    delete from private.product_usage_daily where user_id=subject;
    return false;
  end if;
  select * into pol from private.product_usage_policy where singleton and enabled
    and notice_version=p_notice_version and notice_hash=p_notice_hash
    and exists (select 1 from private.beta_privacy_notices n where n.published
      and n.version=p_notice_version and n.content_hash=p_notice_hash
      and n.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(n.content,'UTF8')),'hex'))
    for share;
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

-- Only enumerated feature entry points; no clinical data, searches, prompts,
-- identifiers, URL parameters, client timestamps or arbitrary payload.
create function public.product_usage_record(p_module text,p_platform text)
returns boolean language plpgsql security definer set search_path=''
as $$
declare
  subject uuid := auth.uid();
  pol private.product_usage_policy;
begin
  if subject is null then return false; end if;
  if p_module is null or p_platform is null or p_module not in (
    'app_open','catalog','calculator','assistant','patients','agenda','hospital',
    'inventory','cash','group_i','emergency','rcp','anesthesia','toxicology',
    'production','exotics','scanner'
  ) or p_platform not in ('android','ios','web','other') then return false; end if;
  if exists(select 1 from private.platform_admins where user_id=subject and enabled)
    then return false; end if;
  select p.* into pol from private.product_usage_policy p where p.singleton and p.enabled
    and exists(select 1 from private.beta_privacy_notices n where n.published
      and n.version=p.notice_version and n.content_hash=p.notice_hash
      and n.content_hash=pg_catalog.encode(pg_catalog.sha256(pg_catalog.convert_to(n.content,'UTF8')),'hex')) for share;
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

-- No individual-user access from the administration UI, even with MFA.
create function public.platform_product_usage_stats(p_days integer default 7)
returns jsonb language plpgsql stable security definer set search_path=''
as $$
declare
  today date := (now() at time zone 'UTC')::date;
  result jsonb;
begin
  perform private.require_platform_admin();
  if p_days is null or p_days not in (1,7,30) then raise exception 'unsupported_usage_window'; end if;
  if not exists(select 1 from private.product_usage_policy p where p.singleton and p.enabled
    and exists(select 1 from private.beta_privacy_notices n where n.published
      and n.version=p.notice_version and n.content_hash=p.notice_hash))
    then return jsonb_build_object('available',false); end if;
  select jsonb_build_object(
    'available',true,'days',p_days,'timezone','UTC',
    'active_accounts',count(distinct user_id) filter(where module='app_open'),
    'module_accounts',(
      select coalesce(jsonb_agg(jsonb_build_object('module',m.module,'accounts',m.accounts)
        order by m.accounts desc,m.module),'[]'::jsonb)
      from (select module,count(distinct user_id) as accounts
        from private.product_usage_daily d where day between today-p_days+1 and today
          and module<>'app_open'
          and exists(select 1 from private.product_usage_consent c
            join private.product_usage_policy p on p.singleton and p.enabled and
              p.notice_version=c.notice_version and p.notice_hash=c.notice_hash
            where c.user_id=d.user_id and c.granted)
          and not exists(select 1 from private.platform_admins a where a.user_id=d.user_id and a.enabled)
          group by module) m
    ),
    'measured_at',now()
  ) into result from private.product_usage_daily where day between today-p_days+1 and today
    and exists(select 1 from private.product_usage_consent c
      join private.product_usage_policy p on p.singleton and p.enabled and
        p.notice_version=c.notice_version and p.notice_hash=c.notice_hash
      where c.user_id=product_usage_daily.user_id and c.granted)
    and not exists(select 1 from private.platform_admins a where a.user_id=product_usage_daily.user_id and a.enabled);
  return result;
end $$;

-- Before activation, schedule daily maintenance with the database owner.
-- This routine is not granted to app users.
create function private.product_usage_purge()
returns void language sql security definer set search_path=''
as $$ delete from private.product_usage_daily
  where day < (now() at time zone 'UTC')::date - 89; $$;

revoke all on function public.product_usage_status(),
  public.product_usage_set_consent(boolean,text,text),
  public.product_usage_record(text,text),
  public.platform_product_usage_stats(integer) from public, anon, authenticated;
grant execute on function public.product_usage_status(),
  public.product_usage_set_consent(boolean,text,text),
  public.product_usage_record(text,text),
  public.platform_product_usage_stats(integer) to authenticated;
revoke all on function private.product_usage_purge() from public, anon, authenticated;
commit;
