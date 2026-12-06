-- Fresh connection after commit. The previous call's client output was discarded.
select * from private.emergency_retry_test_context \gset
begin;
create function pg_temp.assert_true(v boolean,msg text) returns void language plpgsql as $$begin if v is distinct from true then raise exception 'ASSERT: %',msg;end if;end$$;
create function pg_temp.expect_error(sql text,expected text) returns void language plpgsql as $$begin
 begin execute sql;exception when others then if position(expected in sqlerrm)>0 then return;end if;raise;end;
 raise exception 'Expected rejection: %',expected;
end$$;
select pg_temp.assert_true(:'expected_id'::uuid is not null,'first event committed');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000111',true);
set local role authenticated;
select pg_temp.assert_true(public.emergency_event_append(:'case_id'::uuid,:'episode_id'::uuid,'rcp',:'observed'::timestamptz,'{"kind":"note","notes":"Synthetic committed retry"}',:'operation')=:'expected_id'::uuid,'retry returns committed identity');
select pg_temp.assert_true(public.emergency_event_append(:'case_id'::uuid,:'episode_id'::uuid,'rcp',:'observed'::timestamptz,'{"kind":"note","notes":"Synthetic committed retry"}',:'operation')=:'expected_id'::uuid,'repeated retry returns committed identity');
select pg_temp.expect_error(format('select public.emergency_event_append(%L,%L,%L,%L,%L,%L)',
 :'case_id',:'episode_id','rcp',:'observed','{"kind":"note","notes":"Different payload"}',:'operation'),'operation_payload_changed');
select pg_temp.expect_error(format('select public.emergency_event_append(%L,%L,%L,%L,%L,%L)',
 :'case_id',gen_random_uuid(),'rcp',:'observed','{"kind":"note","notes":"Synthetic committed retry"}',:'operation'),'operation_payload_changed');
select pg_temp.expect_error(format('select public.emergency_event_append(%L,%L,%L,%L,%L,%L)',
 :'second_case_id',:'episode_id','rcp',:'observed','{"kind":"note","notes":"Synthetic committed retry"}',:'operation'),'operation_payload_changed');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000113',true);
set local role authenticated;
select pg_temp.expect_error(format('select public.emergency_events_list(%L)',:'case_id'),'clinical_access_denied');
select pg_temp.expect_error(format('select public.emergency_event_append(%L,%L,%L,%L,%L,%L)',
 :'case_id',:'episode_id','rcp',:'observed','{"kind":"note","notes":"Synthetic committed retry"}',:'operation'),'clinical_access_denied');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000112',true);
set local role authenticated;
select pg_temp.expect_error(format('select public.emergency_event_append(%L,%L,%L,%L,%L,%L)',
 :'case_id',:'episode_id','rcp',:'observed','{"kind":"note","notes":"Synthetic committed retry"}',:'operation'),'explicit_procedure_permission_required');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000111',true);
set local role authenticated;
select public.clinical_authorization_revoke((select id from public.person_procedure_authorizations where case_id=:'case_id'::uuid and scope='cuidados' and person_id=auth.uid()),'Synthetic retry revocation',repeat('f',48));
select pg_temp.expect_error(format('select public.emergency_event_append(%L,%L,%L,%L,%L,%L)',
 :'case_id',:'episode_id','rcp',:'observed','{"kind":"note","notes":"Synthetic committed retry"}',:'operation'),'case_authorization_required');
reset role;
select pg_temp.assert_true((select count(*) from private.emergency_events where episode_id=:'episode_id'::uuid)=1,'one committed event');
select pg_temp.assert_true((select count(*) from private.emergency_episodes where id=:'episode_id'::uuid)=1,'one episode');
select pg_temp.assert_true((select count(*) from private.vet_operation_receipts where clinic_id=:'clinic_id'::uuid and operation_id=:'operation')=1,'one receipt');
select pg_temp.assert_true((select entity_id from private.vet_operation_receipts where clinic_id=:'clinic_id'::uuid and operation_id=:'operation')=:'expected_id'::uuid,'receipt points to event');
select pg_temp.assert_true((select count(*) from public.audit_log where action='emergency_event_appended' and entity_id=:'expected_id')=1,'one append audit');
select pg_temp.assert_true((select recorded_by from private.emergency_events where id=:'expected_id'::uuid)='00000000-0000-0000-0000-000000000111'::uuid,'server actor retained');
rollback;
