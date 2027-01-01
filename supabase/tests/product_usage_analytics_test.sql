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

-- Scoped live-shaped QA with global policy OFF. Synthetic identity and notice
-- only; no public notice publication and no external accounts can send events.
\ir ../proposed/product_usage_connected_qa_20261230.sql
update private.product_usage_policy set enabled=false,notice_version=null,notice_hash=null;
insert into auth.users values
  ('00000000-0000-0000-0000-000000000004'),
  ('00000000-0000-0000-0000-000000000005'),
  ('00000000-0000-0000-0000-000000000006');
insert into private.product_usage_account_class values
  ('00000000-0000-0000-0000-000000000004','test'),
  ('00000000-0000-0000-0000-000000000005','test'),
  ('00000000-0000-0000-0000-000000000006','external');
insert into private.product_usage_qa_access
  (user_id,enabled,expires_at,notice_version,notice_content,notice_hash)
select id,true,now()+interval '1 hour','qa-telemetry-test','Synthetic QA only',
  encode(sha256(convert_to('Synthetic QA only','UTF8')),'hex')
from auth.users where id in ('00000000-0000-0000-0000-000000000004',
  '00000000-0000-0000-0000-000000000006');
do $$begin
  if has_table_privilege('authenticated','private.product_usage_qa_access','SELECT')
    or has_function_privilege('authenticated','private.product_usage_effective_notice(uuid)','EXECUTE')
    or has_function_privilege('authenticated','private.product_usage_lock_effective_notice(uuid)','EXECUTE')
    then raise exception 'QA helper/allowlist ACL leak'; end if;
end $$;
set role authenticated;
set test.subject='00000000-0000-0000-0000-000000000005';
do $$begin
  if public.product_usage_status()->>'available' is distinct from 'false'
    or public.product_usage_record('app_open','web')
    or public.product_usage_set_consent(true,'qa-telemetry-test','forged')
    or public.product_usage_set_consent(false,null,null)
    then raise exception 'non-allowlisted test accepted'; end if;
end $$;
set test.subject='00000000-0000-0000-0000-000000000006';
do $$begin
  if public.product_usage_status()->>'available' is distinct from 'false'
    or public.product_usage_record('app_open','web')
    or public.product_usage_set_consent(false,null,null)
    then raise exception 'external account accepted in QA'; end if;
end $$;
set test.subject='00000000-0000-0000-0000-000000000002';
do $$begin
  if public.product_usage_set_consent(false,null,null)
    then raise exception 'admin refusal incorrectly granted'; end if;
end $$;
reset role;
do $$begin
  if exists(select 1 from private.product_usage_consent where user_id in (
    '00000000-0000-0000-0000-000000000002',
    '00000000-0000-0000-0000-000000000005',
    '00000000-0000-0000-0000-000000000006'))
    then raise exception 'ineligible refusal created a consent row'; end if;
end $$;
set role authenticated;
set test.subject='00000000-0000-0000-0000-000000000004';
do $$begin
  if public.product_usage_set_consent(false,null,null)
    or public.product_usage_status()->>'granted' is distinct from 'false'
    or public.product_usage_record('app_open','web')
    then raise exception 'eligible refusal failed'; end if;
end $$;
reset role;
do $$begin
  if not exists(select 1 from private.product_usage_consent
    where user_id='00000000-0000-0000-0000-000000000004' and not granted)
    then raise exception 'eligible explicit refusal not recorded'; end if;
end $$;
set role authenticated;
set test.subject='00000000-0000-0000-0000-000000000004';
do $$declare
  status jsonb:=public.product_usage_status();
  instance uuid:='00000000-0000-4000-8000-000000000020';
  session uuid:='00000000-0000-4000-8000-000000000021';
begin
  if status->>'notice_content' is distinct from 'Synthetic QA only'
    or status->>'granted' is distinct from 'false'
    or public.product_usage_record('app_open','web')
    or public.product_usage_record_lifecycle('first_open','web',instance,null,instance)
    or public.product_usage_set_consent(true,'qa-telemetry-test','forged')
    then raise exception 'QA pre-consent gate failed'; end if;
  if not public.product_usage_set_consent(true,'qa-telemetry-test',status->>'notice_hash')
    or not public.product_usage_record('app_open','web')
    or not public.product_usage_record('calculator','web')
    or not public.product_usage_record('calculator','web')
    or not public.product_usage_record_lifecycle('first_open','web',instance,null,instance)
    or not public.product_usage_record_lifecycle('session_start','web',instance,session,session)
    then raise exception 'QA opt-in capture failed'; end if;
end $$;
set test.admin='yes';
do $$begin
  if public.platform_product_usage_stats(7)->>'available' is distinct from 'false'
    or public.platform_product_lifecycle_stats(30)->>'available' is distinct from 'false'
    then raise exception 'QA turned on public aggregates'; end if;
end $$;
reset role;
do $$begin
  if (select enabled from private.product_usage_policy) or
     (select count(*) from private.product_usage_daily where user_id='00000000-0000-0000-0000-000000000004')<>2 or
     (select count(*) from private.product_usage_sessions where user_id='00000000-0000-0000-0000-000000000004')<>1
    then raise exception 'QA scope or dedup failed'; end if;
end $$;
update private.product_usage_qa_access set enabled=false
  where user_id='00000000-0000-0000-0000-000000000004';
set role authenticated;
set test.subject='00000000-0000-0000-0000-000000000004';
do $$begin
  if public.product_usage_status()->>'available' is distinct from 'false'
    or public.product_usage_record('catalog','web')
    or public.product_usage_set_consent(false,null,null)
    then raise exception 'closure or withdrawal failed'; end if;
end $$;
reset role;
do $$begin
  if exists(select 1 from private.product_usage_daily where user_id='00000000-0000-0000-0000-000000000004')
    or exists(select 1 from private.product_usage_instances where user_id='00000000-0000-0000-0000-000000000004')
    or exists(select 1 from private.product_usage_sessions where user_id='00000000-0000-0000-0000-000000000004')
    or exists(select 1 from private.product_usage_receipts where user_id='00000000-0000-0000-0000-000000000004')
    or exists(select 1 from private.product_usage_cohort where user_id='00000000-0000-0000-0000-000000000004')
    or not exists(select 1 from private.product_usage_consent
      where user_id='00000000-0000-0000-0000-000000000004' and not granted
        and notice_version is null and notice_hash is null)
    then raise exception 'QA withdrawal left telemetry or consent grant'; end if;
end $$;
select 'connected QA: isolated allowlist, test classification, consent, lifecycle, closure and purge OK' as result;
update private.product_usage_qa_access set enabled=true,expires_at=now()-interval '1 minute'
  where user_id='00000000-0000-0000-0000-000000000004';
set role authenticated;
set test.subject='00000000-0000-0000-0000-000000000004';
do $$begin
  if public.product_usage_status()->>'available' is distinct from 'false'
    or public.product_usage_record('catalog','web')
    then raise exception 'expired QA grant allowed'; end if;
end $$;
reset role;
-- Normal gate still requires a published global notice, and the synthetic QA
-- notice must never unlock the ordinary product path.
update private.product_usage_policy p set enabled=true,notice_version=n.version,notice_hash=n.content_hash
  from private.beta_privacy_notices n where n.version='v2';
set role authenticated;
set test.subject='00000000-0000-0000-0000-000000000006';
do $$declare status jsonb:=public.product_usage_status();begin
  if status->>'notice_version' is distinct from 'v2'
    or public.product_usage_set_consent(true,'qa-telemetry-test','forged')
    or not public.product_usage_set_consent(true,'v2',status->>'notice_hash')
    or not public.product_usage_record('app_open','web')
    then raise exception 'global notice semantics changed'; end if;
end $$;
reset role;
select 'QA expiry and ordinary published notice contract OK' as result;

-- Candidate QA-only feature observation. No real accounts/data.
\ir ../proposed/product_usage_feature_presence_qa_20270101.sql
do $$begin
  if has_function_privilege('anon','public.product_usage_record_feature(text,text)','EXECUTE') or
     has_function_privilege('authenticated','public.product_usage_record_feature(text,text)','EXECUTE')
    then raise exception 'feature permission not closed'; end if;
end $$;
-- Only the disposable fixture receives temporary permission.
grant execute on function public.product_usage_record_feature(text,text) to authenticated;
set role authenticated;
set test.subject='00000000-0000-0000-0000-000000000006';
do $$begin
  if public.product_usage_record_feature('feature_ocr_text','web')
    then raise exception 'global collection incorrectly enables QA feature'; end if;
end $$;
reset role;
update private.product_usage_policy set enabled=false,notice_version=null,notice_hash=null;
update private.product_usage_qa_access set enabled=true,created_at=now(),expires_at=now()+interval '15 minutes'
  where user_id='00000000-0000-0000-0000-000000000004';
set role authenticated;
set test.subject='00000000-0000-0000-0000-000000000006';
do $$begin
  if public.product_usage_record_feature('feature_dictation_text','web')
    then raise exception 'external accepted'; end if;
end $$;
set test.subject='00000000-0000-0000-0000-000000000004';
do $$declare status jsonb:=public.product_usage_status();begin
  if public.product_usage_record_feature('feature_dictation_text','web')
    or not public.product_usage_set_consent(true,status->>'notice_version',status->>'notice_hash')
    or not public.product_usage_record_feature('feature_dictation_text','web')
    or not public.product_usage_record_feature('feature_dictation_text','web')
    or not public.product_usage_record_feature('feature_ocr_text','web')
    or not public.product_usage_record_feature('feature_ocr_text','web')
    or not public.product_usage_record_feature('feature_calculation_result','web')
    or not public.product_usage_record_feature('feature_calculation_result','web')
    or not public.product_usage_record_feature('feature_calculation_blocked','web')
    or not public.product_usage_record_feature('feature_calculation_blocked','web')
    or not public.product_usage_record_feature('feature_ai_send_done','web')
    or not public.product_usage_record_feature('feature_ai_send_done','web')
    or public.product_usage_record('feature_ai_send_done','web')
    or not public.product_usage_record_feature('feature_local_tool_open','web')
    or not public.product_usage_record_feature('feature_local_tool_open','web')
    or public.product_usage_record('feature_local_tool_open','web')
    or not public.product_usage_record_feature('feature_local_record_saved','web')
    or not public.product_usage_record_feature('feature_local_record_saved','web')
    or public.product_usage_record('feature_local_record_saved','web')
    or public.product_usage_record('feature_calculation_result','web')
    or public.product_usage_record('feature_calculation_blocked','web')
    or public.product_usage_record_feature('arbitrary-text','web')
    or public.product_usage_record_feature('feature_ocr_text','invalid')
    or public.product_usage_record('feature_ocr_text','web')
  then raise exception 'feature consent, allowlist, or module isolation failed'; end if;
end $$;
reset role;
do $$begin
  if (select count(*) from private.product_usage_daily where user_id='00000000-0000-0000-0000-000000000004'
    and module in ('feature_dictation_text','feature_ocr_text',
      'feature_calculation_result','feature_calculation_blocked',
      'feature_ai_send_done','feature_local_tool_open','feature_local_record_saved'))<>7
    then raise exception 'feature dedup failed'; end if;
end $$;
update private.product_usage_qa_access set enabled=false where user_id='00000000-0000-0000-0000-000000000004';
set role authenticated;
do $$begin
  if public.product_usage_record_feature('feature_ocr_text','web') or public.product_usage_set_consent(false,null,null)
    then raise exception 'closed feature gate or withdrawal failed'; end if;
end $$;
reset role;
do $$begin
  if exists(select 1 from private.product_usage_daily where user_id='00000000-0000-0000-0000-000000000004')
    then raise exception 'withdrawal kept feature data'; end if;
end $$;
revoke all on function public.product_usage_record_feature(text,text) from authenticated;
select 'feature QA: closed ACL, consent, isolated allowlist, daily dedup, withdrawal OK' as result;
