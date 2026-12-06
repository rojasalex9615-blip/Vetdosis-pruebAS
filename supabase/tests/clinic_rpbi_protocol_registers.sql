begin;
create function pg_temp.assert_true(value boolean, message text)
returns void language plpgsql as $$
begin
  if value is distinct from true then raise exception 'ASSERT: %',message; end if;
end
$$;
create function pg_temp.expect_error(statement text, expected text)
returns void language plpgsql as $$
begin
  begin
    execute statement;
  exception when others then
    if position(expected in sqlerrm)>0 then return; end if;
    raise;
  end;
  raise exception 'Expected rejection: %',expected;
end
$$;
select id as clinic from public.clinics
where name='Synthetic medication permissions' \gset
select set_config('test.clinic',:'clinic',false);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000150',false);
set role authenticated;
select public.permission_grant(:'clinic','00000000-0000-0000-0000-000000000151',
  'rpbi.read',null,clock_timestamp()+interval '1 day','Synthetic');
select public.permission_grant(:'clinic','00000000-0000-0000-0000-000000000151',
  'rpbi.record',null,clock_timestamp()+interval '1 day','Synthetic') as rpbi_grant \gset
select public.permission_grant(:'clinic','00000000-0000-0000-0000-000000000151',
  'protocol.read',null,clock_timestamp()+interval '1 day','Synthetic');
select public.permission_grant(:'clinic','00000000-0000-0000-0000-000000000151',
  'protocol.manage',null,clock_timestamp()+interval '1 day','Synthetic');
select public.permission_grant(:'clinic','00000000-0000-0000-0000-000000000151',
  'protocol.approve',null,clock_timestamp()+interval '1 day','Synthetic') as approve_grant \gset
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000151',false);
set role authenticated;
select set_config('test.rpbi',jsonb_build_object('title','Synthetic lot',
  'stage','generation','waste_type','Synthetic classification','area','Synthetic area',
  'quantity_status','unknown','observed_at',
  to_char(clock_timestamp() at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'))::text,false);
select public.clinic_register_append(:'clinic','rpbi',
  current_setting('test.rpbi')::jsonb,null,repeat('a1',24)) as root \gset
select pg_temp.assert_true(public.clinic_register_append(:'clinic','rpbi',
  current_setting('test.rpbi')::jsonb,null,repeat('a1',24))=:'root',
  'RPBI retry duplicated');
select pg_temp.expect_error($q$select public.clinic_register_append(
  current_setting('test.clinic')::uuid,'rpbi',
  current_setting('test.rpbi')::jsonb||'{"quantity":"0","unit":"test"}',
  null,repeat('a2',24))$q$,'unknown_quantity_has_value');
select pg_temp.expect_error($q$select public.clinic_register_append(
  current_setting('test.clinic')::uuid,'rpbi',
  current_setting('test.rpbi')::jsonb||'{"stage":"collection"}',
  null,repeat('a2',24))$q$,'previous_register_required');
select pg_temp.expect_error($q$select public.clinic_register_append(
  current_setting('test.clinic')::uuid,'rpbi',
  current_setting('test.rpbi')::jsonb||'{"actor_id":"forged"}',
  null,repeat('a2',24))$q$,'invalid_register_field');
select public.clinic_register_append(:'clinic','rpbi',
  current_setting('test.rpbi')::jsonb||'{"stage":"storage","quantity_status":"measured","quantity":"0","unit":"test","reason":"Synthetic move"}',
  :'root',repeat('a3',24)) as movement \gset
select pg_temp.assert_true(jsonb_array_length(
  public.clinic_register_list(:'clinic','rpbi')->'records')=2,'RPBI history lost');

select set_config('test.protocol', '{"title":"Synthetic procedure","document_reference":"Synthetic source",
  "version":"test-1","applicability":"Synthetic scope","steps":"Synthetic steps","status":"draft"}',false);
select public.clinic_register_append(:'clinic','protocol',
  current_setting('test.protocol')::jsonb,null,repeat('b1',24)) as draft \gset
select set_config('test.draft',:'draft',false);
select pg_temp.expect_error($q$select public.clinic_register_append(
  current_setting('test.clinic')::uuid,'protocol',
  current_setting('test.protocol')::jsonb||
    '{"steps":"Changed","status":"approved","reviewed":"true","reason":"Synthetic review"}',
  current_setting('test.draft')::uuid,repeat('b2',24))$q$,'exact_protocol_review_required');
select public.clinic_register_append(:'clinic','protocol',
  current_setting('test.protocol')::jsonb||
    '{"status":"approved","reviewed":"true","reason":"Synthetic review"}',
  :'draft',repeat('b2',24)) as approval \gset
select pg_temp.assert_true(public.clinic_register_append(:'clinic','protocol',
  current_setting('test.protocol')::jsonb||
    '{"status":"approved","reviewed":"true","reason":"Synthetic review"}',
  :'draft',repeat('b2',24))=:'approval','approval retry duplicated');
select pg_temp.assert_true(jsonb_array_length(
  public.clinic_register_list(:'clinic','protocol')->'records')=2,'protocol history lost');
reset role;
set role authenticated;
select pg_temp.expect_error($q$select public.clinic_register_list(
  '00000000-0000-0000-0000-000000000999','rpbi')$q$,'explicit_permission_required');
reset role;
select pg_temp.expect_error($q$update private.clinic_register_events set data='{}'$q$,
  'append_only_permission_record');
set role anon;
select pg_temp.expect_error('select public.clinic_register_list(null,null)','permission denied');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000150',false);
set role authenticated;
select public.permission_revoke(:'rpbi_grant','Synthetic revoke');
select public.permission_revoke(:'approve_grant','Synthetic approval revoke');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000151',false);
set role authenticated;
select pg_temp.expect_error($q$select public.clinic_register_append(
  current_setting('test.clinic')::uuid,'rpbi',current_setting('test.rpbi')::jsonb,
  null,repeat('a1',24))$q$,'explicit_permission_required');
select pg_temp.expect_error($q$select public.clinic_register_append(
  current_setting('test.clinic')::uuid,'protocol',
  current_setting('test.protocol')::jsonb||
    '{"status":"approved","reviewed":"true","reason":"Synthetic review"}',
  current_setting('test.draft')::uuid,repeat('b2',24))$q$,'explicit_permission_required');
reset role;
rollback;
