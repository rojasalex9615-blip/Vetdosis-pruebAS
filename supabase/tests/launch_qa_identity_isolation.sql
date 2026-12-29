\set ON_ERROR_STOP on
begin;
create function pg_temp.assert_true(v boolean,msg text) returns void language plpgsql as $$begin if v is distinct from true then raise exception 'ASSERT: %',msg;end if;end$$;
create function pg_temp.expect_error(stmt text,expected text) returns void language plpgsql as $$begin begin execute stmt;exception when others then if position(expected in sqlerrm)>0 then return;end if;raise;end;raise exception 'Expected rejection: %',expected;end$$;
create function pg_temp.request() returns uuid language plpgsql as $$
declare uid uuid=gen_random_uuid();workspace uuid;req uuid;
begin
 insert into auth.users(id,email,email_confirmed_at) values(uid,'reconcile-'||uid::text||'@example.test',now());
 perform set_config('request.jwt.claim.sub',uid::text,true);
 workspace=public.personal_workspace_create();
 insert into public.subscription_revocations(grant_id,reason)
 select g.id,'Synthetic existing benefit cleared' from public.subscription_grants g where g.clinic_id=workspace
 on conflict(grant_id) do nothing;
 req=public.plan_request(workspace,'individual_complete','monthly',repeat('b',48));
 return req;
end$$;

select pg_temp.request() as req_a \gset
select requested_by actor_a,clinic_id clinic_a from public.subscription_requests where id=:'req_a' \gset
select pg_temp.request() as req_b \gset
select requested_by actor_b,clinic_id clinic_b from public.subscription_requests where id=:'req_b' \gset
select pg_temp.assert_true(not exists(select 1 from private.launch_qa_identity_allowlist),'no identities preapproved');
select pg_temp.assert_true(not has_table_privilege('service_role','private.launch_qa_identity_allowlist','SELECT'),'no service role allowlist read');
select pg_temp.assert_true(not has_table_privilege('authenticated','private.launch_qa_identity_allowlist','INSERT'),'no authenticated self enrollment');
insert into private.launch_qa_identity_allowlist(account_id,clinic_id) values(:'actor_a',:'clinic_a');
select pg_temp.assert_true(private.launch_qa_allowed(:'clinic_a',:'actor_a'),'exact pair admitted');
select pg_temp.assert_true(not private.launch_qa_allowed(:'clinic_b',:'actor_a'),'account not sufficient');
select pg_temp.assert_true(not private.launch_qa_allowed(:'clinic_a',:'actor_b'),'workspace not sufficient');
update private.launch_trial_policy set enabled=true;
update private.paid_launch_policy set enabled=true;
update private.paid_launch_stripe_policy set enabled=true,stripe_account='acct_synthetic';
select set_config('request.jwt.claim.sub',:'actor_b',true);
set local role authenticated;
select pg_temp.assert_true(public.plan_dashboard(:'clinic_b')->>'billing_enabled'='false','unlisted dashboard paid hidden');
select pg_temp.assert_true(public.plan_dashboard(:'clinic_b')->'launch_trial'->>'eligible'='false','unlisted dashboard trial hidden');
select pg_temp.assert_true(public.plan_dashboard(:'clinic_b')->'launch_checkout'->>'eligible'='false','unlisted dashboard checkout hidden');
select pg_temp.expect_error(format('select public.billing_request_read(%L)',:'req_b'),'pricing_not_published');
select pg_temp.expect_error(format('select public.launch_trial_start(%L,''individual_complete'')',:'clinic_b'),'launch_qa_identity_required');
reset role;
set local role service_role;
select pg_temp.expect_error(format('select public.paid_launch_stripe_reserve_offer(%L,%L,''acct_synthetic'',false,''launch'')',:'req_b',:'actor_b'),'launch_qa_identity_required');
select pg_temp.expect_error(format('select public.paid_launch_stripe_reserve_offer(%L,%L,''acct_synthetic'',false,''regular'')',:'req_b',:'actor_b'),'launch_qa_identity_required');
reset role;
select set_config('request.jwt.claim.sub',:'actor_a',true);
set local role authenticated;
select pg_temp.assert_true(public.plan_dashboard(:'clinic_a')->>'billing_enabled'='true','listed dashboard paid visible');
select pg_temp.assert_true(public.plan_dashboard(:'clinic_a')->'launch_trial'->>'eligible'='true','listed trial eligible');
select pg_temp.assert_true(public.plan_dashboard(:'clinic_a')->'launch_checkout'->>'eligible'='true','listed checkout eligible');
select pg_temp.assert_true(public.billing_request_read(:'req_a')->>'price_cents'='19900','listed can read unpublished quote');
reset role;
select pg_temp.assert_true(not exists(select 1 from public.subscription_plans where published),'no globally published plan');
update private.launch_qa_identity_allowlist set created_at=now()-interval '2 hours',expires_at=now()-interval '1 hour';
select pg_temp.assert_true(not private.launch_qa_allowed(:'clinic_a',:'actor_a'),'expired allowance rejected');
select pg_temp.expect_error(format('select public.launch_trial_start(%L,''individual_complete'')',:'clinic_a'),'launch_qa_identity_required');
select pg_temp.assert_true(not exists(select 1 from private.launch_trial_claims),'no claims for rejected identities');
select pg_temp.assert_true(not exists(select 1 from private.paid_launch_reservations),'no reservations for rejected identities');
rollback;
