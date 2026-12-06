begin;
create function pg_temp.assert_true(value boolean, message text)
returns void language plpgsql as $$
begin
  if value is distinct from true then
    raise exception 'ASSERT: %', message;
  end if;
end
$$;

create function pg_temp.expect_error(statement text, expected text)
returns void language plpgsql as $$
begin
  begin
    execute statement;
  exception when others then
    if position(expected in sqlerrm)>0 then
      return;
    end if;
    raise;
  end;
  raise exception 'Expected rejection: %', expected;
end
$$;
-- Run after the hospital care-results fixtures and candidate 18B.
select id as clinic from public.clinics
where name='Synthetic medication permissions' \gset
select set_config('test.clinic', :'clinic', false);
select set_config('request.jwt.claim.sub',
  '00000000-0000-0000-0000-000000000150', false);
set role authenticated;
select public.permission_grant(:'clinic',
  '00000000-0000-0000-0000-000000000151', 'hospital.report',
  null, clock_timestamp()+interval '1 day', 'Synthetic monitoring test');
reset role;
insert into public.hospital_stays(
  id, clinic_id, patient_id, cage, admitted_by, admitted_at)
values ('00000000-0000-0000-0000-000000000870', :'clinic',
  '00000000-0000-0000-0000-000000000700', 'Synthetic monitoring',
  '00000000-0000-0000-0000-000000000151', clock_timestamp()-interval '1 hour');
select set_config('request.jwt.claim.sub',
  '00000000-0000-0000-0000-000000000151', false);
set role authenticated;
select set_config('test.monitoring_data', jsonb_build_object(
  'kind','fluid','code','flush','status','measured',
  'observed_at',to_char(clock_timestamp() at time zone 'UTC',
    'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),'volume_ml','0')::text, false);
select public.hospital_monitoring_append(:'clinic',
  '00000000-0000-0000-0000-000000000870',
  '00000000-0000-0000-0000-000000000700',
  current_setting('test.monitoring_data')::jsonb, repeat('ab',24)) as recorded \gset
select pg_temp.assert_true(public.hospital_monitoring_append(:'clinic',
  '00000000-0000-0000-0000-000000000870',
  '00000000-0000-0000-0000-000000000700',
  current_setting('test.monitoring_data')::jsonb, repeat('ab',24))=:'recorded',
  'monitoring retry duplicated record');
select pg_temp.assert_true(jsonb_array_length(public.hospital_monitoring_list(
  :'clinic','00000000-0000-0000-0000-000000000870')->'records')=1,
  'monitoring list lost or duplicated zero-volume record');
select pg_temp.assert_true((public.hospital_monitoring_list(
  :'clinic','00000000-0000-0000-0000-000000000870')->'records'->0->>'volume_ml')::numeric=0,
  'measured zero was converted to absence');
select pg_temp.expect_error($q$select public.hospital_monitoring_append(
  current_setting('test.clinic')::uuid,
  '00000000-0000-0000-0000-000000000870',
  '00000000-0000-0000-0000-000000000700',
  current_setting('test.monitoring_data')::jsonb||'{"volume_ml":"1"}',
  repeat('ab',24))$q$, 'operation_payload_changed');
select pg_temp.expect_error($q$select public.hospital_monitoring_append(
  current_setting('test.clinic')::uuid,
  '00000000-0000-0000-0000-000000000870',
  '00000000-0000-0000-0000-000000000701',
  current_setting('test.monitoring_data')::jsonb, repeat('ac',24))$q$,
  'stay_patient_not_found');
select pg_temp.expect_error($q$select public.hospital_monitoring_append(
  current_setting('test.clinic')::uuid,
  '00000000-0000-0000-0000-000000000870',
  '00000000-0000-0000-0000-000000000700',
  current_setting('test.monitoring_data')::jsonb||'{"actor_id":"forged"}',
  repeat('ac',24))$q$, 'invalid_monitoring_data');
reset role;
select pg_temp.assert_true((select count(*)=1
  from private.hospital_monitoring_events
  where stay_id='00000000-0000-0000-0000-000000000870'),
  'rejected monitoring request changed state');
set role anon;
select pg_temp.expect_error(
  'select public.hospital_monitoring_list(null,null)', 'permission denied');
reset role;

rollback;
