\set ON_ERROR_STOP on
begin;
create function pg_temp.assert_true(v boolean,msg text) returns void language plpgsql as $$begin if v is distinct from true then raise exception 'ASSERT: %',msg;end if;end$$;
create function pg_temp.expect_error(stmt text,expected text) returns void language plpgsql as $$begin begin execute stmt;exception when others then if position(expected in sqlerrm)>0 then return;end if;raise;end;raise exception 'Expected rejection: %',expected;end$$;

select pg_temp.assert_true((select count(*) from public.subscription_plans where code<>'free')=3,'three paid plan codes');
select pg_temp.assert_true(not exists(select 1 from public.subscription_plans where published),'checkout still disabled');
select pg_temp.assert_true((select monthly_cents=9900 and annual_cents=99000 and patient_limit=500 and storage_bytes=1073741824 from public.subscription_plans where code='individual'),'basic price and quotas');
select pg_temp.assert_true((select monthly_cents=19900 and patient_limit=5000 and storage_bytes=2147483648 and not team from public.subscription_plans where code='individual_complete'),'full personal quota');
select pg_temp.assert_true((select monthly_cents=49900 and team from public.subscription_plans where code='clinic'),'clinic price and team');
select pg_temp.assert_true((private.plan_offer_projection_v2('individual',array['individual_plus'],array['small','production'])->>'max_areas')::int=2,'bundle gives exactly 2 areas');
select pg_temp.assert_true(private.plan_offer_projection_v2('individual',array['individual_plus'],array['small','production'])=private.plan_offer_projection_v2('individual',array['extra_area','storage_1gb'],array['small','production']),'package projection equals separate extras');
select pg_temp.expect_error($q$select private.plan_offer_projection_v2('individual',array['extra_area'],array['small','exotic','production'])$q$,'practice_limit');
select pg_temp.expect_error($q$select private.plan_offer_projection_v2('individual',array['individual_plus','extra_area'],array['small'])$q$,'overlapping_extension');
select pg_temp.expect_error($q$select private.plan_offer_projection_v2('individual_complete',array['extra_area'],array['small'])$q$,'incompatible_extension');
select pg_temp.assert_true((private.plan_offer_projection_v2('individual_complete',array['storage_1gb'],array[]::text[])->>'storage_bytes')::bigint=3221225472,'full storage extension');
select pg_temp.assert_true((private.plan_offer_projection_v2('individual_complete',array[]::text[],array[]::text[])->>'max_areas')::int=3,'full practice entitlement projection');

insert into auth.users(id,email,email_confirmed_at) values('00000000-0000-0000-0000-000000000298','plan-v2-fixture@example.test',now());
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000298',true);
set local role authenticated;
select public.personal_workspace_create() as personal \gset
select public.plan_request(:'personal','individual','monthly',repeat('a',48)) as basic \gset
select public.plan_request(:'personal','individual_complete','monthly',repeat('b',48)) as complete \gset
select pg_temp.assert_true(public.plan_dashboard(:'personal')->'effective'->>'code'='free','interest cannot grant');
select pg_temp.assert_true(public.plan_dashboard(:'personal')->>'offer_catalog_version'='2','versioned commercial copy');
select pg_temp.expect_error(format($q$select public.plan_request(%L,'clinic','monthly',repeat('c',48))$q$,:'personal'),'plan_workspace_mismatch');
select pg_temp.expect_error(format('select public.billing_request_read(%L)',:'complete'),'pricing_not_published');
select pg_temp.expect_error(format($q$select public.plan_grant_server(%L,'individual_complete','gift',now(),now()+interval '1 day','forged')$q$,:'personal'),'permission denied');
reset role;
select pg_temp.assert_true((select price_cents=9900 from public.subscription_requests where id=:'basic'),'basic request server price');
select pg_temp.assert_true((select price_cents=19900 from public.subscription_requests where id=:'complete'),'full request server price');
set local role service_role;
select public.plan_grant_server(:'personal','individual_complete','gift',now()-interval '1 minute',now()+interval '1 day','qa:full:gift');
reset role;
select pg_temp.assert_true((private.plan_for(:'personal')).code='individual_complete','trusted full grant not aliased');
select pg_temp.assert_true(not (private.plan_for(:'personal')).team,'full personal cannot grant team');
rollback;
