\set ON_ERROR_STOP on
begin;
create function pg_temp.assert_true(v boolean,msg text) returns void language plpgsql as $$begin if v is distinct from true then raise exception 'ASSERT: %',msg;end if;end$$;
create function pg_temp.expect_error(stmt text,expected text) returns void language plpgsql as $$begin begin execute stmt;exception when others then if position(expected in sqlerrm)>0 then return;end if;raise;end;raise exception 'Expected rejection: %',expected;end$$;
insert into auth.users(id,email,email_confirmed_at) values
 ('00000000-0000-0000-0000-000000000291','trial1@example.test',now()),
 ('00000000-0000-0000-0000-000000000292','trial2@example.test',now()),
 ('00000000-0000-0000-0000-000000000293','trial3@example.test',null),
 ('00000000-0000-0000-0000-000000000294','trial4@example.test',now()),
 ('00000000-0000-0000-0000-000000000295','expired-personal@example.test',now()),
 ('00000000-0000-0000-0000-000000000290','expired-clinic@example.test',now());
select pg_temp.assert_true((select not enabled and launch_cap=50 and launch_used=0 from private.launch_trial_policy),'confirmed disabled 50 activation policy');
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
select public.plan_request(:'p1','individual_complete','monthly',repeat('d',48)) as request1 \gset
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
-- Clinic plan requires explicit workspace management, not merely role label.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000294',true);
set local role authenticated;
select public.create_clinic('Synthetic trial clinic') as c1 \gset
select pg_temp.expect_error(format('select public.launch_trial_start(%L,''clinic'')',:'c1'),'workspace_manage_required');
reset role;
insert into private.member_permission_grants(clinic_id,user_id,member_since,code,granted_by,valid_until,reason)
select clinic_id,user_id,created_at,'workspace.manage',user_id,now()+interval '60 days','QA explicit management'
from public.clinic_members where clinic_id=:'c1';
set local role authenticated;
select pg_temp.expect_error(format('select public.launch_trial_start(%L,''individual_complete'')',:'c1'),'trial_workspace_mismatch');
select pg_temp.assert_true((public.launch_trial_start(:'c1','clinic')->>'days')::int=15,'clinic trial claim');
select public.personal_workspace_create() as p4 \gset
select pg_temp.expect_error(format('select public.launch_trial_start(%L,''individual_complete'')',:'p4'),'account_trial_used');
reset role;
select pg_temp.assert_true(private.team_plan(:'c1'),'clinic team entitlement');
-- Historical fixtures simulate expiry without mutating the immutable grant history.
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000295',true);
set local role authenticated;
select public.personal_workspace_create() as expired_personal \gset
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000290',true);
set local role authenticated;
select public.create_clinic('Synthetic expired clinic') as expired_clinic \gset
reset role;
insert into public.subscription_grants(clinic_id,plan_code,source,starts_at,ends_at,reference)
values (:'expired_personal','individual_complete','trial',now()-interval '31 days',now()-interval '1 day','test:expired-personal'),
       (:'expired_clinic','clinic','trial',now()-interval '31 days',now()-interval '1 day','test:expired-clinic');
insert into private.launch_trial_claims(account_id,clinic_id,grant_id,days)
select '00000000-0000-0000-0000-000000000295'::uuid,clinic_id,id,30 from public.subscription_grants where reference='test:expired-personal'
union all
select '00000000-0000-0000-0000-000000000290'::uuid,clinic_id,id,30 from public.subscription_grants where reference='test:expired-clinic';
select pg_temp.assert_true(not private.team_plan(:'expired_clinic'),'team plan expires');
select pg_temp.assert_true((select count(*)=1 from public.clinic_members where clinic_id=:'expired_clinic'),'clinic members preserved');
select pg_temp.assert_true((private.plan_for(:'expired_personal')).code='free','expiry falls back to free');
select pg_temp.assert_true((select count(*)=1 from private.launch_trial_claims where clinic_id=:'expired_personal'),'claim history retained');
select pg_temp.assert_true((select count(*)=1 from public.subscription_grants where clinic_id=:'expired_personal' and source='trial'),'expired grant retained');
set local role anon;
select pg_temp.expect_error(format('select public.launch_trial_start(%L,''individual_complete'')',:'p1'),'permission denied');
reset role;
rollback;