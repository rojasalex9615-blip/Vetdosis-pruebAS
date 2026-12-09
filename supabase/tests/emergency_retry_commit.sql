-- A previous uncommitted attempt must leave neither event nor receipt.
do $$begin
 if exists(select 1 from private.emergency_events where episode_id=(select episode_id from private.emergency_retry_test_context))
 or exists(select 1 from private.emergency_episodes where id=(select episode_id from private.emergency_retry_test_context))
 or exists(select 1 from public.audit_log where action='emergency_event_appended' and details->>'episode_id'=(select episode_id::text from private.emergency_retry_test_context))
 or exists(select 1 from private.vet_operation_receipts where clinic_id=(select clinic_id from private.emergency_retry_test_context) and user_id='00000000-0000-0000-0000-000000000111' and operation_id=(select operation from private.emergency_retry_test_context))
 then raise exception 'rollback_left_emergency_side_effects'; end if;
end$$;
-- Local isolated fixture only; no remote project access.
select * from private.emergency_retry_test_context \gset
begin;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000111',true);
set local role authenticated;
select public.emergency_event_append(:'case_id'::uuid,:'episode_id'::uuid,'rcp',:'observed'::timestamptz,'{"kind":"note","notes":"Synthetic committed retry"}',:'operation') as saved \gset
reset role;
update private.emergency_retry_test_context set expected_id=:'saved'::uuid;
commit;
