-- Empty disposable PostgreSQL only. No deployed schemas or credentials.
create role anon;
create role authenticated;
create schema auth;
create schema private;
create table auth.users (id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('test.subject',true),'')::uuid
$$;
create function private.require_platform_admin() returns void language plpgsql as $$
begin
  if current_setting('test.admin',true) is distinct from 'yes' then
    raise exception 'fixture gate denies' using errcode='42501';
  end if;
end $$;
create table private.platform_admins (user_id uuid,enabled boolean);
create table private.beta_privacy_notices (
  version text primary key, content text not null, content_hash text not null,
  published boolean not null
);
insert into auth.users values('00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-000000000002');
insert into private.platform_admins values('00000000-0000-0000-0000-000000000002',true);
insert into private.beta_privacy_notices values
  ('v1','Synthetic notice',encode(sha256(convert_to('Synthetic notice','UTF8')),'hex'),true),
  ('v2','Synthetic changed notice',encode(sha256(convert_to('Synthetic changed notice','UTF8')),'hex'),true);
\ir ../proposed/product_usage_analytics_20261221.sql

do $$begin
  if has_function_privilege('anon','public.product_usage_record(text,text)','EXECUTE')
    or has_table_privilege('authenticated','private.product_usage_daily','SELECT')
    or has_function_privilege('authenticated','private.product_usage_purge()','EXECUTE')
  then raise exception 'ACL leaks analytics'; end if;
end $$;
set role authenticated;
set test.subject = '00000000-0000-0000-0000-000000000001';
do $$begin
  if public.product_usage_status()->>'available' is distinct from 'false'
    or public.product_usage_record('app_open','web')
    then raise exception 'default policy not off'; end if;
  begin
    perform public.platform_product_usage_stats();
    raise exception 'non-admin stats allowed';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;
update private.product_usage_policy p set enabled=true,notice_version=n.version,notice_hash=n.content_hash
  from private.beta_privacy_notices n where n.version='v1';
set role authenticated;
do $$declare status jsonb;begin
  status:=public.product_usage_status();
  if status->>'notice_content' is distinct from 'Synthetic notice'
    or status->>'granted' is distinct from 'false'
    or public.product_usage_record('app_open','web')
    or public.product_usage_set_consent(true,'v1','forged')
  then raise exception 'notice or pre-consent gate failed'; end if;
  if not public.product_usage_set_consent(true,'v1',status->>'notice_hash')
    or not public.product_usage_record('app_open','web')
    or not public.product_usage_record('app_open','web')
    or not public.product_usage_record('calculator','web')
    or public.product_usage_record('name:synthetic','web')
    or public.product_usage_record('app_open','invalid')
  then raise exception 'allowlist, opt-in or record failed'; end if;
end $$;
reset role;
do $$begin
  if (select count(*) from private.product_usage_daily)<>2 then
    raise exception 'dedup failed'; end if;
end $$;
set role authenticated;
set test.admin='yes';
do $$declare stats jsonb;begin
  stats:=public.platform_product_usage_stats(7);
  if stats->>'active_accounts' is distinct from '1'
    or stats->'module_accounts'->0->>'module' is distinct from 'calculator'
    or stats->'module_accounts'->0->>'accounts' is distinct from '1'
  then raise exception 'aggregate mismatch: %',stats; end if;
  if public.product_usage_set_consent(false,null,null)
    or public.product_usage_record('app_open','web')
  then raise exception 'withdrawal not honored'; end if;
end $$;
reset role;
do $$begin
  if exists(select 1 from private.product_usage_daily) then
    raise exception 'withdrawal did not erase'; end if;
end $$;
set role authenticated;
set test.subject='00000000-0000-0000-0000-000000000002';
do $$begin
  if public.product_usage_status()->>'available' is distinct from 'false'
    or public.product_usage_record('app_open','web')
  then raise exception 'platform admin telemetry'; end if;
end $$;
reset role;
set role authenticated;
set test.subject='00000000-0000-0000-0000-000000000001';
do $$begin
  if not public.product_usage_set_consent(true,'v1',public.product_usage_status()->>'notice_hash')
    or not public.product_usage_record('app_open','web')
  then raise exception 'regrant failed'; end if;
end $$;
reset role;
update private.product_usage_policy p set notice_version=n.version,notice_hash=n.content_hash
  from private.beta_privacy_notices n where n.version='v2';
set role authenticated;
do $$begin
  if public.product_usage_status()->>'granted' is distinct from 'false'
    or public.product_usage_record('app_open','web')
    or public.platform_product_usage_stats(7)->>'active_accounts' is distinct from '0'
  then raise exception 'stale notice still used'; end if;
  if not public.product_usage_set_consent(true,'v2',public.product_usage_status()->>'notice_hash')
  then raise exception 'new consent failed'; end if;
end $$;
reset role;
do $$begin
  if exists(select 1 from private.product_usage_daily) then
    raise exception 'old notice retained in metrics'; end if;
end $$;
select 'product usage: fail closed, published notice, ACL, dedup, purge, admin gate, version change OK' as result;

\ir ../proposed/product_usage_lifecycle_20261223.sql
insert into private.product_usage_account_class values('00000000-0000-0000-0000-000000000001','external');
insert into auth.users values('00000000-0000-0000-0000-000000000003');
insert into private.product_usage_account_class values('00000000-0000-0000-0000-000000000003','test');
set role authenticated;
set test.subject='00000000-0000-0000-0000-000000000001';
do $$declare
  instance uuid:='00000000-0000-4000-8000-000000000011';
  session uuid:='00000000-0000-4000-8000-000000000012';
begin
  if public.product_usage_record_lifecycle('session_start','web',instance,session,session)
    then raise exception 'session accepted without first observation'; end if;
  if not public.product_usage_record('app_open','web') or
     not public.product_usage_record('calculator','web') then
    raise exception 'external daily module fixture'; end if;
  if not public.product_usage_record_lifecycle('first_open','web',instance,null,instance)
    or not public.product_usage_record_lifecycle('first_open','web',instance,null,instance)
    or public.product_usage_record_lifecycle('session_start','android',instance,session,session)
    or not public.product_usage_record_lifecycle('session_start','web',instance,session,session)
    or not public.product_usage_record_lifecycle('session_start','web',instance,session,session)
    or public.product_usage_record_lifecycle('first_open','web',instance,null,session)
    then raise exception 'lifecycle idempotence/allowlist'; end if;
end $$;
set test.subject='00000000-0000-0000-0000-000000000003';
do $$declare
  instance uuid:='00000000-0000-4000-8000-000000000013';
  session uuid:='00000000-0000-4000-8000-000000000014';
begin
  if public.product_usage_record_lifecycle('first_open','android',instance,null,instance)
    or not public.product_usage_set_consent(true,'v2',public.product_usage_status()->>'notice_hash')
    or not public.product_usage_record('app_open','android')
    or not public.product_usage_record_lifecycle('first_open','android',instance,null,instance)
    or not public.product_usage_record_lifecycle('session_start','android',instance,session,session)
    then raise exception 'test class consent gate'; end if;
end $$;
reset role;
do $$begin
  if (select count(*) from private.product_usage_receipts)<>4
    or (select count(*) from private.product_usage_sessions)<>2
    then raise exception 'duplicate logical occurrences'; end if;
end $$;
-- Historical timestamps chosen by the fixture owner, never by a client.
update private.product_usage_cohort set first_day=(now() at time zone 'UTC')::date-8
  where user_id='00000000-0000-0000-0000-000000000001';
insert into private.product_usage_sessions values
  ('00000000-0000-0000-0000-000000000001','00000000-0000-4000-8000-000000000011',
   '00000000-0000-4000-8000-000000000015',(now() at time zone 'UTC')::date-7),
  ('00000000-0000-0000-0000-000000000001','00000000-0000-4000-8000-000000000011',
   '00000000-0000-4000-8000-000000000016',(now() at time zone 'UTC')::date-1);
set role authenticated;
set test.admin='yes';
do $$declare stats jsonb;begin
  stats:=public.platform_product_lifecycle_stats(30);
  if stats->>'installation_verified' is distinct from 'false'
    or not exists(select 1 from jsonb_array_elements(stats->'counts') a where a->>'class'='external'
      and a->>'native_first_observed'='0' and a->>'web_first_observed'='1'
      and a->>'active_1d'='1' and a->'module_accounts'->0->>'module'='calculator')
    or not exists(select 1 from jsonb_array_elements(stats->'counts') a where a->>'class'='test'
      and a->>'native_first_observed'='1')
    or not exists(select 1 from jsonb_array_elements(stats->'retention') a where a->>'class'='external'
      and a->>'day_offset'='7' and a->>'mature_accounts'='1' and a->>'returned_accounts'='1')
    or not exists(select 1 from jsonb_array_elements(stats->'retention') a where a->>'class'='external'
      and a->>'day_offset'='30' and a->>'mature_accounts'='0')
    then raise exception 'lifecycle aggregation incorrect: %',stats; end if;
end $$;
set test.subject='00000000-0000-0000-0000-000000000001';
select public.product_usage_set_consent(false,null,null);
reset role;
do $$begin
  if exists(select 1 from private.product_usage_sessions where user_id='00000000-0000-0000-0000-000000000001')
    or exists(select 1 from private.product_usage_receipts where user_id='00000000-0000-0000-0000-000000000001')
    or exists(select 1 from private.product_usage_cohort where user_id='00000000-0000-0000-0000-000000000001')
    then raise exception 'lifecycle withdrawal not erased'; end if;
end $$;
update private.product_usage_cohort set first_day=(now() at time zone 'UTC')::date-100;
update private.product_usage_sessions set day=(now() at time zone 'UTC')::date-100;
select private.product_usage_purge();
do $$begin
  if exists(select 1 from private.product_usage_sessions) or exists(select 1 from private.product_usage_cohort where first_day is not null)
    then raise exception 'purge did not remove old observations'; end if;
end $$;
select 'lifecycle: account class, idempotent receipts, mature cohort, withdrawal and purge OK' as result;
