\set ON_ERROR_STOP on
begin;
create function pg_temp.assert_true(v boolean,msg text) returns void language plpgsql as $$begin if v is distinct from true then raise exception 'ASSERT: %',msg;end if;end$$;
create function pg_temp.expect_error(stmt text,expected text) returns void language plpgsql as $$begin begin execute stmt;exception when others then if position(expected in sqlerrm)>0 then return;end if;raise;end;raise exception 'Expected rejection: %',expected;end$$;
insert into auth.users(id,email,email_confirmed_at) values
 ('00000000-0000-0000-0000-000000000291','trial1@example.test',now()),
 ('00000000-0000-0000-0000-000000000292','trial2@example.test',now()),
 ('00000000-0000-0000-0000-000000000293','trial3@example.test',null);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000291',true);
set local role authenticated;
select public.personal_workspace_create() as p1 \gset
select pg_temp.expect_error(format('select public.launch_trial_start(%L,''individual_complete'')',:'p1'),'trial_disabled');
reset role;
update private.launch_trial_policy set enabled=true,launch_cap=1;
set local role authenticated;
select pg_temp.assert_true((public.plan_dashboard(:'p1')->'launch_trial'->>'eligible')::boolean,'eligible owner');
select pg_temp.expect_error(format('select public.launch_trial_start(%L,''clinic'')',:'p1'),'trial_workspace_mismatch');
select public.launch_trial_start(:'p1','individual_complete') as claim1 \gset
select pg_temp.assert_true((:'claim1'::jsonb->>'days')::int=30,'first claim thirty days');
select pg_temp.assert_true(public.launch_trial_start(:'p1','individual_complete')=:'claim1'::jsonb,'retry exactly same claim');
select pg_temp.assert_true(public.plan_dashboard(:'p1')->'effective'->>'code'='individual_complete','grant effective');
select public.plan_request(:'p1','individual_complete','monthly',repeat('r',48)) as request1 \gset
select pg_temp.expect_error(format('select public.billing_request_read(%L)',:'request1'),'free_trial_no_automatic_charge');
reset role;
select pg_temp.assert_true(not private.team_plan(:'p1'),'personal grant cannot grant team');
select pg_temp.assert_true((select launch_used=1 from private.launch_trial_policy),'idempotent quota');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000292',true);
set local role authenticated;
select public.personal_workspace_create() as p2 \gset
select pg_temp.expect_error(format('select public.launch_trial_start(%L,''individual_complete'')',:'p1'),'workspace_manage_required');
select pg_temp.assert_true((public.launch_trial_start(:'p2','individual_complete')->>'days')::int=15,'cap exhausted fifteen days');
reset role;
select pg_temp.assert_true((select launch_used=1 from private.launch_trial_policy),'quota not exceeded');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000293',true);
set local role authenticated;
select pg_temp.expect_error(format('select public.launch_trial_start(%L,''individual_complete'')',:'p2'),'verified_account_required');
reset role;
-- Simulate elapsed time in synthetic fixture only, leave grants and records intact.
update public.subscription_grants set starts_at=now()-interval '31 days',ends_at=now()-interval '1 day' where clinic_id=:'p1' and source='trial';
select pg_temp.assert_true((private.plan_for(:'p1')).code='free','expiry falls back to free');
select pg_temp.assert_true((select count(*)=1 from private.launch_trial_claims where clinic_id=:'p1'),'claim history retained');
select pg_temp.assert_true((select count(*)=1 from public.subscription_grants where clinic_id=:'p1' and source='trial'),'expired grant retained');
set local role anon;
select pg_temp.expect_error(format('select public.launch_trial_start(%L,''individual_complete'')',:'p1'),'permission denied');
reset role;
rollback;