\set ON_ERROR_STOP on
begin;
create function pg_temp.assert_true(v boolean,msg text) returns void language plpgsql as $$begin if v is distinct from true then raise exception 'ASSERT: %',msg;end if;end$$;
create function pg_temp.expect_error(stmt text,expected text) returns void language plpgsql as $$begin begin execute stmt;exception when others then if position(expected in sqlerrm)>0 then return;end if;raise;end;raise exception 'Expected rejection: %',expected;end$$;
create function pg_temp.synthetic_request() returns uuid language plpgsql as $$
declare uid uuid=gen_random_uuid();workspace uuid;req uuid;
begin
 insert into auth.users(id,email,email_confirmed_at) values(uid,'stripe-launch-'||uid::text||'@example.test',now());
 perform set_config('request.jwt.claim.sub',uid::text,true);
 workspace=public.personal_workspace_create();
 -- Fixture may have an onboarding/migration grant. End it append-only for QA,
 -- never alter or delete existing grants.
 insert into public.subscription_revocations(grant_id,reason)
 select g.id,'Synthetic test benefit cleared' from public.subscription_grants g where g.clinic_id=workspace
 on conflict(grant_id) do nothing;
 req=public.plan_request(workspace,'individual_complete','monthly',repeat('j',48));
 return req;
end$$;
select pg_temp.assert_true((select not enabled and stripe_account is null from private.paid_launch_stripe_policy),'adapter off by default');
select pg_temp.assert_true((select not enabled from private.paid_launch_policy),'reservation off by default');
select pg_temp.synthetic_request() as a_request \gset
select requested_by as a_actor,clinic_id as a_clinic from public.subscription_requests where id=:'a_request' \gset
select pg_temp.expect_error(format('select public.paid_launch_stripe_reserve(%L,%L,''acct_synthetic'',false)',:'a_request',:'a_actor'),'paid_launch_stripe_disabled_or_wrong_account');
-- Enable only inside this disposable transaction.
update private.paid_launch_policy set enabled=true;
update private.paid_launch_stripe_policy set enabled=true,stripe_account='acct_synthetic';
update public.subscription_plans set published=true where code='individual_complete';
select pg_temp.expect_error(format('select public.paid_launch_stripe_reserve(%L,%L,''acct_other'',false)',:'a_request',:'a_actor'),'paid_launch_stripe_disabled_or_wrong_account');
select pg_temp.expect_error(format('select public.paid_launch_stripe_reserve(%L,%L,''acct_synthetic'',true)',:'a_request',:'a_actor'),'paid_launch_stripe_disabled_or_wrong_account');
select pg_temp.expect_error(format('select public.paid_launch_stripe_reserve(%L,%L,''acct_synthetic'',false)',:'a_request',gen_random_uuid()),'paid_launch_owner_required');
select public.paid_launch_stripe_reserve(:'a_request',:'a_actor','acct_synthetic',false)->>'id' as a_claim \gset
select pg_temp.assert_true(public.paid_launch_stripe_reserve(:'a_request',:'a_actor','acct_synthetic',false)->>'id'=:'a_claim','reserve idempotent');
select pg_temp.expect_error(format('select public.paid_launch_stripe_bind(%L,''acct_synthetic'',false,''cs_live_test'',''cus_a'',''price_a'')',:'a_claim'),'paid_launch_test_session_required');
select public.paid_launch_stripe_bind(:'a_claim','acct_synthetic',false,'cs_test_a','cus_a','price_a');
select pg_temp.assert_true(public.paid_launch_stripe_find('cs_test_a','acct_synthetic',false)->>'id'=:'a_claim','canonical session lookup');
select pg_temp.expect_error(format('select public.paid_launch_stripe_bind(%L,''acct_synthetic'',false,''cs_test_a'',''cus_other'',''price_a'')',:'a_claim'),'paid_launch_provider_binding_conflict');
select (date_trunc('second',now())-interval '30 days') as start0,(date_trunc('second',now())+interval '1 minute') as end0,(date_trunc('second',now())+interval '30 days 1 minute') as end1 \gset
select pg_temp.expect_error(format('select public.paid_launch_stripe_invoice(%L,''acct_synthetic'',false,''cs_test_a'',''cus_a'',''price_other'',''sub_a'',''in_a'',''evt_a'',10000,''mxn'',%L,%L,''subscription_create'',''pi_a'',''ch_a'')',:'a_claim',:'start0',:'end0'),'paid_launch_invoice_binding_conflict');
select pg_temp.expect_error(format('select public.paid_launch_stripe_invoice(%L,''acct_synthetic'',false,''cs_test_a'',''cus_a'',''price_a'',''sub_a'',''in_a'',''evt_a'',19900,''mxn'',%L,%L,''subscription_create'',''pi_a'',''ch_a'')',:'a_claim',:'start0',:'end0'),'paid_launch_invoice_binding_conflict');
select pg_temp.assert_true((select state='bound' from private.paid_launch_reservations where id=:'a_claim'),'failed verification changes no slot');
select public.paid_launch_stripe_invoice(:'a_claim','acct_synthetic',false,'cs_test_a','cus_a','price_a','sub_a','in_a','evt_a',10000,'mxn',:'start0',:'end0','subscription_create','pi_a','ch_a') as a_paid \gset
select pg_temp.assert_true((select state='paid' from private.paid_launch_reservations where id=:'a_claim'),'verified first payment consumes slot');
select pg_temp.assert_true(public.paid_launch_stripe_has_invoice('in_a',:'a_claim','acct_synthetic',false),'receipt exists');
select pg_temp.assert_true((select price_cents=19900 from public.subscription_requests where id=:'a_request'),'regular request remains immutable');
select pg_temp.assert_true((select amount_cents=10000 and subscription_id='sub_a' from public.subscription_payments where id=:'a_paid'),'discounted exact payment');
select pg_temp.assert_true(public.paid_launch_stripe_invoice(:'a_claim','acct_synthetic',false,'cs_test_a','cus_a','price_a','sub_a','in_a','evt_a_replay',10000,'mxn',:'start0',:'end0','subscription_create','pi_a','ch_a')=:'a_paid','duplicate invoice idempotent');
select pg_temp.expect_error(format('select public.paid_launch_stripe_invoice(%L,''acct_synthetic'',false,''cs_test_a'',''cus_a'',''price_a'',''sub_a'',''in_a'',''evt_a_replay'',10000,''mxn'',%L,%L,''subscription_create'',''pi_other'',''ch_a'')',:'a_claim',:'start0',:'end0'),'paid_launch_invoice_reference_conflict');
select pg_temp.assert_true((select count(*)=1 from public.subscription_grants where clinic_id=:'a_clinic' and source='subscription'),'one grant despite replay');
update public.subscription_plans set monthly_cents=22900 where code='individual_complete';
select pg_temp.expect_error(format('select public.paid_launch_stripe_invoice(%L,''acct_synthetic'',false,''cs_test_a'',''cus_a'',''price_a'',''sub_a'',''in_b'',''evt_b'',10000,''mxn'',%L,%L,''subscription_cycle'',''pi_a'',''ch_a'')',:'a_claim',:'end0',:'end1'),'duplicate key');
select pg_temp.assert_true(not exists(select 1 from public.subscription_payments where invoice_id='in_b') and not exists(select 1 from public.subscription_grants where reference='stripe:invoice:in_b'),'receipt collision rolls back payment and grant');
select public.paid_launch_stripe_invoice(:'a_claim','acct_synthetic',false,'cs_test_a','cus_a','price_a','sub_a','in_b','evt_b',10000,'mxn',:'end0',:'end1','subscription_cycle','pi_b','ch_b');
select pg_temp.assert_true((select count(*)=2 from public.subscription_payments where request_id=:'a_request' and amount_cents=10000),'renewal keeps launch price after repricing');
select pg_temp.expect_error(format('select public.paid_launch_stripe_terminal(%L,''acct_synthetic'',false,''cs_test_a'',''evt_wrong'',''expired_unpaid_session'')',:'a_claim'),'paid_launch_expiry_conflict');
select public.paid_launch_stripe_terminal(:'a_claim','acct_synthetic',false,'sub_a','evt_ended','ended_subscription');
select pg_temp.assert_true((select state='ended' from private.paid_launch_reservations where id=:'a_claim'),'cancellation retains consumed slot');
select pg_temp.assert_true((select count(*)=2 from public.subscription_revocations v join private.paid_launch_stripe_receipts r on r.grant_id=v.grant_id where r.reservation_id=:'a_claim'),'termination revokes active/future paid grants append-only');
select pg_temp.assert_true(public.paid_launch_stripe_invoice(:'a_claim','acct_synthetic',false,'cs_test_a','cus_a','price_a','sub_a','in_a','evt_a_after_end',10000,'mxn',:'start0',:'end0','subscription_create','pi_a','ch_a')=:'a_paid','replay after termination does not reactivate');
update public.subscription_plans set monthly_cents=19900 where code='individual_complete';
select pg_temp.synthetic_request() as b_request \gset
select requested_by as b_actor,clinic_id as b_clinic from public.subscription_requests where id=:'b_request' \gset
insert into public.subscription_grants(clinic_id,plan_code,source,starts_at,ends_at,reference)
values(:'b_clinic','individual_complete','gift',now(),now()+interval '1 day','stripe-test-gift');
select pg_temp.expect_error(format('select public.paid_launch_stripe_reserve(%L,%L,''acct_synthetic'',false)',:'b_request',:'b_actor'),'paid_launch_benefit_active');
insert into public.subscription_revocations(grant_id,reason) select id,'Cleared synthetic benefit' from public.subscription_grants where reference='stripe-test-gift';
select public.paid_launch_stripe_reserve(:'b_request',:'b_actor','acct_synthetic',false)->>'id' as b_claim \gset
select public.paid_launch_stripe_bind(:'b_claim','acct_synthetic',false,'cs_test_b','cus_b','price_b');
select public.paid_launch_stripe_terminal(:'b_claim','acct_synthetic',false,'cs_test_b','evt_expired','expired_unpaid_session');
select pg_temp.assert_true((select state='released' from private.paid_launch_reservations where id=:'b_claim'),'verified expired unpaid slot released');
select pg_temp.expect_error(format('select public.paid_launch_stripe_invoice(%L,''acct_synthetic'',false,''cs_test_b'',''cus_b'',''price_b'',''sub_b'',''in_late'',''evt_late'',10000,''mxn'',%L,%L,''subscription_create'',''pi_late'',''ch_late'')',:'b_claim',:'start0',:'end0'),'paid_launch_terminal_no_grant');
select pg_temp.assert_true(not exists(select 1 from public.subscription_payments where request_id=:'b_request'),'released slot cannot grant');
select pg_temp.assert_true(not has_function_privilege('authenticated','public.paid_launch_stripe_reserve(uuid,uuid,text,boolean)','EXECUTE'),'authenticated no reserve access');
select pg_temp.assert_true(not has_function_privilege('service_role','public.paid_launch_stripe_invoice(uuid,text,boolean,text,text,text,text,text,text,bigint,text,timestamptz,timestamptz,text,text,text)','EXECUTE'),'service role no invoice runtime access');
select pg_temp.assert_true(not has_function_privilege('anon','public.paid_launch_stripe_bind(uuid,text,boolean,text,text,text)','EXECUTE'),'anonymous no binding access');
rollback;
