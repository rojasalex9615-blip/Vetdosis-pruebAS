\set ON_ERROR_STOP on
begin;
create function pg_temp.assert_true(v boolean,msg text) returns void language plpgsql as $$begin if v is distinct from true then raise exception 'ASSERT: %',msg;end if;end$$;
create function pg_temp.expect_error(stmt text,expected text) returns void language plpgsql as $$begin begin execute stmt;exception when others then if position(expected in sqlerrm)>0 then return;end if;raise;end;raise exception 'Expected rejection: %',expected;end$$;
create function pg_temp.synthetic_request(p_period text default 'monthly') returns uuid language plpgsql as $$
declare uid uuid=gen_random_uuid();workspace uuid;req uuid;
begin
 insert into auth.users(id,email,email_confirmed_at) values(uid,'paid-launch-'||uid::text||'@example.test',now());
 perform set_config('request.jwt.claim.sub',uid::text,true);
 workspace=public.personal_workspace_create();
 req=public.plan_request(workspace,'individual_complete',p_period,repeat('e',48));
 return req;
end$$;
select pg_temp.assert_true((select not enabled and cap=100 from private.paid_launch_policy),'paid quota disabled by default');
select pg_temp.synthetic_request() as a_request \gset
select requested_by as a_actor from public.subscription_requests where id=:'a_request' \gset
select pg_temp.expect_error(format('select private.paid_launch_reserve(%L,%L)',:'a_request',:'a_actor'),'paid_launch_disabled');
update private.paid_launch_policy set enabled=true;
update public.subscription_plans set published=true where code='individual_complete';
select pg_temp.expect_error(format('select private.paid_launch_reserve(%L,%L)',:'a_request',gen_random_uuid()),'paid_launch_owner_required');
select (private.paid_launch_reserve(:'a_request',:'a_actor')).id as a_claim \gset
select pg_temp.assert_true((private.paid_launch_reserve(:'a_request',:'a_actor')).id=:'a_claim','same request idempotent');
select pg_temp.assert_true((select launch_amount=10000 and regular_amount=19900 from private.paid_launch_reservations where id=:'a_claim'),'frozen price');
select (private.paid_launch_bind(:'a_claim','cs_a','cus_a','price_a')).id;
select pg_temp.expect_error(format('select private.paid_launch_bind(%L,''cs_a'',''cus_wrong'',''price_a'')',:'a_claim'),'paid_launch_provider_binding_conflict');
select pg_temp.expect_error(format('select private.paid_launch_confirm(%L,''cs_a'',''cus_a'',''price_a'',''sub_a'',''in_a'',''evt_a'',19900,''mxn'')',:'a_claim'),'paid_launch_invoice_mismatch');
select pg_temp.expect_error(format('select private.paid_launch_confirm(%L,''cs_a'',''cus_a'',''price_wrong'',''sub_a'',''in_a'',''evt_a'',10000,''mxn'')',:'a_claim'),'paid_launch_invoice_mismatch');
select pg_temp.assert_true((private.paid_launch_confirm(:'a_claim','cs_a','cus_a','price_a','sub_a','in_a','evt_a',10000,'mxn')).state='paid','confirmed first paid');
select pg_temp.assert_true((private.paid_launch_confirm(:'a_claim','cs_a','cus_a','price_a','sub_a','in_a','evt_a_replay',10000,'mxn')).id=:'a_claim','duplicate invoice idempotent');
select pg_temp.assert_true(private.paid_launch_renewal_matches('sub_a','cus_a','price_a',10000,'mxn'),'active frozen price');
select pg_temp.assert_true(not private.paid_launch_renewal_matches('sub_a','cus_a','price_wrong',10000,'mxn'),'changed price rejected');
select pg_temp.expect_error(format('select private.paid_launch_terminal(%L,null,''evt_cancel'',''ended_subscription'')',:'a_claim'),'paid_launch_terminal_invalid');
select pg_temp.expect_error(format('select private.paid_launch_terminal(%L,''cs_a'',''evt_cancel'',''expired_unpaid_session'')',:'a_claim'),'paid_launch_invalid_terminal_state');
select pg_temp.assert_true((private.paid_launch_terminal(:'a_claim','sub_a','evt_a_end','ended_subscription')).state='ended','terminal cancellation retains consumed slot');
select pg_temp.assert_true(not private.paid_launch_renewal_matches('sub_a','cus_a','price_a',10000,'mxn'),'ended promo not renewable');
select pg_temp.synthetic_request() as b_request \gset
select requested_by as b_actor from public.subscription_requests where id=:'b_request' \gset
select (private.paid_launch_reserve(:'b_request',:'b_actor')).id as b_claim \gset
select (private.paid_launch_bind(:'b_claim','cs_b','cus_b','price_b')).id;
select pg_temp.assert_true((private.paid_launch_terminal(:'b_claim','cs_b','evt_b_expired','expired_unpaid_session')).state='released','verified unpaid terminal releases slot');
select pg_temp.expect_error(format('select private.paid_launch_confirm(%L,''cs_b'',''cus_b'',''price_b'',''sub_b'',''in_b'',''evt_b'',10000,''mxn'')',:'b_claim'),'paid_launch_invalid_state');
select pg_temp.synthetic_request('annual') as c_request \gset
select requested_by as c_actor from public.subscription_requests where id=:'c_request' \gset
select (private.paid_launch_reserve(:'c_request',:'c_actor')).id as c_claim \gset
select pg_temp.assert_true((select launch_amount=100000 from private.paid_launch_reservations where id=:'c_claim'),'annual frozen price');
select (private.paid_launch_bind(:'c_claim','cs_c','cus_c','price_c')).id;
select (private.paid_launch_confirm(:'c_claim','cs_c','cus_c','price_c','sub_c','in_c','evt_c',100000,'mxn')).id;
-- Simulate regular catalog repricing; already paid launch stays frozen.
update public.subscription_plans set annual_cents=219000 where code='individual_complete';
select pg_temp.assert_true(private.paid_launch_renewal_matches('sub_c','cus_c','price_c',100000,'mxn'),'active renewal survives regular repricing');
update public.subscription_plans set annual_cents=199000 where code='individual_complete';
-- 98 additional outstanding reservations, global cap counts A ended + C paid.
do $$declare req uuid; actor uuid; claim private.paid_launch_reservations; begin
 for i in 1..98 loop
   req=pg_temp.synthetic_request();select requested_by into actor from public.subscription_requests where id=req;
   claim=private.paid_launch_reserve(req,actor);
 end loop;
end$$;
select pg_temp.assert_true((select count(*)=100 from private.paid_launch_reservations where state<>'released'),'all slots reserved or consumed');
select pg_temp.synthetic_request() as overflow_request \gset
select requested_by as overflow_actor from public.subscription_requests where id=:'overflow_request' \gset
select pg_temp.expect_error(format('select private.paid_launch_reserve(%L,%L)',:'overflow_request',:'overflow_actor'),'paid_launch_capacity_pending');
do $$declare claim private.paid_launch_reservations; suffix text; begin
 for claim in select * from private.paid_launch_reservations where state='reserved' loop
   suffix=replace(claim.id::text,'-','');
   perform private.paid_launch_bind(claim.id,'cs_'||suffix,'cus_'||suffix,'price_'||suffix);
   perform private.paid_launch_confirm(claim.id,'cs_'||suffix,'cus_'||suffix,'price_'||suffix,'sub_'||suffix,'in_'||suffix,'evt_'||suffix,claim.launch_amount,'mxn');
 end loop;
end$$;
select pg_temp.expect_error(format('select private.paid_launch_reserve(%L,%L)',:'overflow_request',:'overflow_actor'),'paid_launch_exhausted');
select pg_temp.assert_true((select count(*)=100 from private.paid_launch_reservations where state in ('paid','ended')),'exactly 100 consumed');
select pg_temp.assert_true(not exists(select 1 from public.subscription_payments),'no real payments recorded');
select pg_temp.assert_true(not exists(select 1 from public.subscription_grants where source='subscription'),'no paid grants created');
set local role authenticated;
select pg_temp.expect_error(format('select private.paid_launch_reserve(%L,%L)',:'overflow_request',:'overflow_actor'),'permission denied');
reset role;
set local role service_role;
select pg_temp.expect_error(format('select private.paid_launch_reserve(%L,%L)',:'overflow_request',:'overflow_actor'),'permission denied');
reset role;
rollback;