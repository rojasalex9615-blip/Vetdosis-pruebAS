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
select pg_temp.assert_true((select not enabled and launch_used=0 and launch_cap=50 from private.launch_trial_policy),'trial off cap 50');
select pg_temp.assert_true((select not enabled and cap=100 from private.paid_launch_policy),'launch off cap 100');
select pg_temp.assert_true((select not enabled and stripe_account is null from private.paid_launch_stripe_policy),'stripe off');
select pg_temp.assert_true(not has_function_privilege('authenticated','public.paid_launch_stripe_reserve_offer(uuid,uuid,text,boolean,text)','EXECUTE'),'authenticated cannot reserve directly');
select pg_temp.assert_true(has_function_privilege('service_role','public.paid_launch_stripe_reserve_offer(uuid,uuid,text,boolean,text)','EXECUTE'),'trusted service role has narrow gated execute');
select pg_temp.assert_true(not has_table_privilege('service_role','private.paid_launch_stripe_risk_events','SELECT'),'no raw risk access');
select pg_temp.request() as request_a \gset
select requested_by actor_a,clinic_id clinic_a from public.subscription_requests where id=:'request_a' \gset
set local role service_role;
select pg_temp.expect_error(format('select public.paid_launch_stripe_reserve_offer(%L,%L,''acct_synthetic'',false,''launch'')',:'request_a',:'actor_a'),'paid_launch_stripe_disabled_or_wrong_account');
reset role;
update private.launch_trial_policy set enabled=true;
update private.paid_launch_policy set enabled=true;
update private.paid_launch_stripe_policy set enabled=true,stripe_account='acct_synthetic';
update public.subscription_plans set published=true where code='individual_complete';
select set_config('request.jwt.claim.sub',:'actor_a',true);
select public.launch_trial_start(:'clinic_a','individual_complete')->>'grant_id' as trial_a \gset
select pg_temp.assert_true((select launch_used=1 from private.launch_trial_policy),'one trial activation');
select pg_temp.expect_error(format('select public.paid_launch_stripe_reserve_offer(%L,%L,''acct_synthetic'',false,''launch'')',:'request_a',:'actor_a'),'free_trial_no_automatic_charge');
select pg_temp.assert_true(not exists(select 1 from private.paid_launch_reservations),'no payment reservation during trial');
select pg_temp.assert_true(private.launch_checkout_status(:'clinic_a',:'actor_a')->>'status'='trial_active','dashboard hides paid checkout during trial');
-- Simulate trial expiration by append-only revocation, never overwrite a grant.
insert into public.subscription_revocations(grant_id,reason) values(:'trial_a','Synthetic trial ended');
select pg_temp.assert_true(private.launch_checkout_status(:'clinic_a',:'actor_a')->>'offer_type'='launch','explicit launch checkout becomes eligible when no active trial');
select pg_temp.expect_error(format('select public.paid_launch_stripe_reserve_offer(%L,%L,''acct_synthetic'',false,''regular'')',:'request_a',:'actor_a'),'paid_launch_offer_available');
set local role service_role;
select public.paid_launch_stripe_reserve_offer(:'request_a',:'actor_a','acct_synthetic',false,'launch')->>'id' as claim_a \gset
select public.paid_launch_stripe_bind(:'claim_a','acct_synthetic',false,'cs_test_a','cus_a','price_a');
reset role;
select pg_temp.expect_error(format('insert into public.subscription_grants(clinic_id,plan_code,source,starts_at,ends_at,reference) values(%L,''individual_complete'',''gift'',now(),now()+interval ''1 day'',''reconcile-gift'')',:'clinic_a'),'workspace_paid_checkout_pending');
select pg_temp.assert_true((select launch_used=1 from private.launch_trial_policy),'paid reservation does not consume a trial slot');
select (date_trunc('second',now())-interval '1 minute') as start0, (date_trunc('second',now())+interval '1 minute') as end0, (date_trunc('second',now())+interval '30 days') as end1 \gset
set local role service_role;
select public.paid_launch_stripe_invoice(:'claim_a','acct_synthetic',false,'cs_test_a','cus_a','price_a','sub_a','in_a','evt_a',10000,'mxn',:'start0',:'end0','subscription_create','pi_a','ch_a');
select public.paid_launch_stripe_record_risk('evt_refund','charge.refunded','ch_a','ch_a','acct_synthetic',false,'pi_a','cus_a',10000,1000,false);
select public.paid_launch_stripe_record_risk('evt_refund','charge.refunded','ch_a','ch_a','acct_synthetic',false,'pi_a','cus_a',10000,1000,false);
select pg_temp.expect_error(format('select public.paid_launch_stripe_invoice(%L,''acct_synthetic'',false,''cs_test_a'',''cus_a'',''price_a'',''sub_a'',''in_renew'',''evt_renew'',10000,''mxn'',%L,%L,''subscription_cycle'',''pi_renew'',''ch_renew'')',:'claim_a',:'end0',:'end1'),'paid_launch_risk_review_pending');
reset role;
select pg_temp.assert_true((select count(*)=1 from private.paid_launch_stripe_risk_events where reservation_id=:'claim_a' and state='pending_review'),'risk event immutable replay');
select pg_temp.assert_true(not exists(select 1 from public.subscription_revocations v join private.paid_launch_stripe_receipts x on x.grant_id=v.grant_id where x.reservation_id=:'claim_a'),'no automatic revocation or refund');
select pg_temp.assert_true((select count(*)=1 from public.subscription_payments where request_id=:'request_a'),'risk pending blocks new grants only');
-- Another fresh account: paid reservation blocks a trial; verified expiry
-- permits card-free trial, and its expired slot is not counted twice.
select pg_temp.request() as request_b \gset
select requested_by actor_b,clinic_id clinic_b from public.subscription_requests where id=:'request_b' \gset
select public.paid_launch_stripe_reserve_offer(:'request_b',:'actor_b','acct_synthetic',false,'launch')->>'id' as claim_b \gset
select public.paid_launch_stripe_bind(:'claim_b','acct_synthetic',false,'cs_test_b','cus_b','price_b');
select pg_temp.expect_error(format('select public.launch_trial_start(%L,''individual_complete'')',:'clinic_b'),'trial_paid_checkout_or_history');
select public.paid_launch_stripe_terminal(:'claim_b','acct_synthetic',false,'cs_test_b','evt_expired_b','expired_unpaid_session');
select public.launch_trial_start(:'clinic_b','individual_complete');
select pg_temp.assert_true((select launch_used=2 from private.launch_trial_policy),'released paid reservation can start trial');
-- Fill to 99 consumed + one held, so regular price is NOT offered yet.
do $$declare req uuid; actor uuid; claim private.paid_launch_reservations; suffix text;
begin
 for i in 1..99 loop
  req=pg_temp.request();select requested_by into actor from public.subscription_requests where id=req;
  claim=private.paid_launch_reserve(req,actor);
  suffix=replace(claim.id::text,'-','');
  perform private.paid_launch_bind(claim.id,'cs_test_'||suffix,'cus_'||suffix,'price_'||suffix);
  if i<=98 then perform private.paid_launch_confirm(claim.id,'cs_test_'||suffix,'cus_'||suffix,'price_'||suffix,'sub_'||suffix,'in_'||suffix,'evt_'||suffix,claim.launch_amount,'mxn');end if;
 end loop;
end$$;
select pg_temp.request() as request_c \gset
select requested_by actor_c,clinic_id clinic_c from public.subscription_requests where id=:'request_c' \gset
select pg_temp.assert_true(private.launch_checkout_status(:'clinic_c',:'actor_c')->>'status'='capacity_pending','pending slots not exhausted');
select pg_temp.expect_error(format('select public.paid_launch_stripe_reserve_offer(%L,%L,''acct_synthetic'',false,''regular'')',:'request_c',:'actor_c'),'paid_launch_capacity_pending');
do $$declare claim private.paid_launch_reservations; suffix text;
begin
 select * into claim from private.paid_launch_reservations where state='bound' and offer_type='launch';
 suffix=replace(claim.id::text,'-','');
 perform private.paid_launch_confirm(claim.id,'cs_test_'||suffix,'cus_'||suffix,'price_'||suffix,'sub_'||suffix,'in_'||suffix,'evt_'||suffix,claim.launch_amount,'mxn');
end$$;
select pg_temp.assert_true((select count(*)=100 from private.paid_launch_reservations where offer_type='launch' and state in ('paid','ended')),'exact 100 consumed');
select pg_temp.assert_true(private.launch_checkout_status(:'clinic_c',:'actor_c')->>'offer_type'='regular','verified exhaustion permits explicit regular only');
select pg_temp.expect_error(format('select public.paid_launch_stripe_reserve_offer(%L,%L,''acct_synthetic'',false,''launch'')',:'request_c',:'actor_c'),'paid_launch_exhausted');
select public.paid_launch_stripe_reserve_offer(:'request_c',:'actor_c','acct_synthetic',false,'regular')->>'id' as claim_c \gset
select pg_temp.assert_true((select offer_type='regular' and launch_amount=19900 and regular_amount=19900 from private.paid_launch_reservations where id=:'claim_c'),'regular exact amount reserved separately');
select public.paid_launch_stripe_bind(:'claim_c','acct_synthetic',false,'cs_test_c','cus_c','price_regular_c');
select public.paid_launch_stripe_invoice(:'claim_c','acct_synthetic',false,'cs_test_c','cus_c','price_regular_c','sub_c','in_c','evt_c',19900,'mxn',:'start0',:'end0','subscription_create','pi_c','ch_c');
select pg_temp.assert_true((select count(*)=100 from private.paid_launch_reservations where offer_type='launch' and state in ('paid','ended')),'regular never consumes launch cap');
select pg_temp.assert_true((select launch_used=2 from private.launch_trial_policy),'independent trial counter');
select pg_temp.assert_true((select amount_cents=19900 from public.subscription_payments where request_id=:'request_c'),'regular paid exact amount');
rollback;
