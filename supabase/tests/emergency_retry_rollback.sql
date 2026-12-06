-- Local isolated fixture only; no remote project access.
select * from private.emergency_retry_test_context \gset
begin;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000111',true);
set local role authenticated;
select public.emergency_event_append(:'case_id'::uuid,:'episode_id'::uuid,'rcp',:'observed'::timestamptz,'{"kind":"note","notes":"Synthetic committed retry"}',:'operation');
rollback;
