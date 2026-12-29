-- Reconciliation of #312 standalone trials and #313/#314 launch Stripe.
-- Candidate only. Apply after #303, #312, #313 and #314 in that order.
-- The two promotions stay separately counted; no plan/policy is enabled.
begin;
do $$begin
 if to_regclass('private.launch_trial_policy') is null or
    to_regclass('private.paid_launch_stripe_policy') is null then
   raise exception 'launch_reconciliation_prerequisites_missing';
 end if;
 if exists(select 1 from private.launch_trial_policy where enabled or launch_used<>0)
    or exists(select 1 from private.launch_trial_claims)
    or exists(select 1 from private.paid_launch_policy where enabled)
    or exists(select 1 from private.paid_launch_stripe_policy where enabled)
    or exists(select 1 from private.paid_launch_reservations)
    or exists(select 1 from public.subscription_payments)
    or exists(select 1 from public.subscription_plans where published)
 then raise exception 'launch_reconciliation_requires_disabled_empty_candidates';end if;
end$$;


-- Generalized contract ledger: launch_amount keeps the historical #313 column
-- name but represents the exact contracted amount for either offer. No remote
-- rows exist by preflight. Only offer_type='launch' consumes the cap.
do $$begin
 if not exists(select 1 from pg_constraint where conrelid='private.paid_launch_reservations'::regclass
  and conname='paid_launch_reservations_check' and pg_get_constraintdef(oid)='CHECK ((regular_amount > launch_amount))')
 then raise exception 'launch_reconciliation_amount_constraint_drift';end if;
end$$;
alter table private.paid_launch_reservations
 add column offer_type text not null default 'launch' check(offer_type in ('launch','regular')),
 drop constraint paid_launch_reservations_check,
 add constraint paid_launch_offer_amount_check check(
  (offer_type='launch' and regular_amount>launch_amount) or
  (offer_type='regular' and regular_amount=launch_amount));
drop index private.paid_launch_account_once;
drop index private.paid_launch_clinic_once;
create unique index paid_launch_account_once on private.paid_launch_reservations(account_id)
 where offer_type='launch' and state<>'released';
create unique index paid_launch_clinic_once on private.paid_launch_reservations(clinic_id)
 where offer_type='launch' and state<>'released';
create unique index paid_checkout_one_active_workspace on private.paid_launch_reservations(clinic_id)
 where state in ('reserved','bound','paid');

create or replace function private.paid_launch_reserve(p_request uuid,p_actor uuid)
returns private.paid_launch_reservations language plpgsql set search_path='' as $$
declare r public.subscription_requests; plan public.subscription_plans;
 offer private.subscription_offers_v2; policy private.paid_launch_policy;
 claim private.paid_launch_reservations; v_paid integer; v_slots integer;
begin
 select * into r from public.subscription_requests where id=p_request;
 if not found or r.requested_by is distinct from p_actor
   or not exists(select 1 from auth.users u where u.id=p_actor and u.email_confirmed_at is not null)
   or not private.workspace_management_authorized(r.clinic_id,p_actor)
 then raise exception 'paid_launch_owner_required';end if;
 if not exists(select 1 from public.account_workspaces w where w.clinic_id=r.clinic_id
     and ((w.kind='personal' and w.owner_id=p_actor and r.plan_code in ('individual','individual_complete'))
         or (w.kind='clinic' and r.plan_code='clinic')))
 then raise exception 'paid_launch_workspace_mismatch';end if;
 select * into policy from private.paid_launch_policy where singleton for update;
 select * into claim from private.paid_launch_reservations where request_id=p_request;
 if found then if claim.offer_type<>'launch' then raise exception 'paid_launch_offer_conflict';end if;return claim;end if;
 if not coalesce(policy.enabled,false) then raise exception 'paid_launch_disabled';end if;
 if exists(select 1 from private.paid_launch_reservations c where c.state<>'released'
    and c.offer_type='launch' and (c.account_id=p_actor or c.clinic_id=r.clinic_id)) then raise exception 'paid_launch_already_reserved_or_consumed';end if;
 if exists(select 1 from private.paid_launch_reservations c where c.clinic_id=r.clinic_id and c.state in ('reserved','bound','paid')) then raise exception 'paid_launch_workspace_checkout_pending';end if;
 if exists(select 1 from public.subscription_payments p join public.subscription_requests req on req.id=p.request_id
   where p.clinic_id=r.clinic_id or req.requested_by=p_actor)
 then raise exception 'previous_paid_subscription';end if;
 select * into plan from public.subscription_plans where code=r.plan_code and published and version=r.plan_version;
 if not found or r.price_cents<>(case r.period when 'annual' then plan.annual_cents else plan.monthly_cents end)
 then raise exception 'paid_launch_stale_quote';end if;
 select * into offer from private.subscription_offers_v2 where plan_code=r.plan_code;
 if not found or offer.launch_customer_cap<>policy.cap then raise exception 'paid_launch_missing_offer';end if;
 select count(*) filter(where state in ('paid','ended')),count(*) filter(where state<>'released')
 into v_paid,v_slots from private.paid_launch_reservations where offer_type='launch';
 if v_paid>=policy.cap then raise exception 'paid_launch_exhausted';end if;
 if v_slots>=policy.cap then raise exception 'paid_launch_capacity_pending';end if;
 insert into private.paid_launch_reservations(request_id,account_id,clinic_id,plan_code,period,version,launch_amount,regular_amount)
 values(r.id,p_actor,r.clinic_id,r.plan_code,r.period,r.plan_version,
   case r.period when 'annual' then offer.launch_annual_cents else offer.launch_monthly_cents end,r.price_cents)
 returning * into claim;
 return claim;
end$$;

create table private.launch_admission_mutex(singleton boolean primary key default true check(singleton));
insert into private.launch_admission_mutex(singleton) values(true);
alter table private.launch_admission_mutex enable row level security;
revoke all on private.launch_admission_mutex from public,anon,authenticated,service_role;
create function private.launch_admission_lock() returns void
language plpgsql set search_path='' as $$
begin
 perform 1 from private.launch_admission_mutex where singleton for update;
 if not found then raise exception 'launch_admission_mutex_missing';end if;
end$$;
revoke all on function private.launch_admission_lock() from public,anon,authenticated,service_role;

-- All non-subscription benefits, without altering existing grants. Legacy gifts,
-- rewards and beta grants cannot begin while payment is actively reserved.
-- Shared ordering: admission row BEFORE trial and paid policy rows; do not
-- introduce reverse lock order. Payment invoices hold a reservation row, not the
-- admission row; trial sees the pending/consumed state and declines safely.
create function private.launch_guard_other_grant() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.source<>'subscription' then
  perform private.launch_admission_lock();
  if exists(select 1 from private.paid_launch_reservations r where r.clinic_id=new.clinic_id and r.state in ('reserved','bound'))
  then raise exception 'workspace_paid_checkout_pending';end if;
 end if;
 return new;
end$$;
revoke all on function private.launch_guard_other_grant() from public,anon,authenticated,service_role;
create trigger launch_admission_guard_new_grant before insert on public.subscription_grants
 for each row execute function private.launch_guard_other_grant();

-- This is a non-authorizing preview; exact capacity and ownership are checked
-- again in the serialized reserve transaction. No public regular-price fallback.
create function private.launch_checkout_status(p_clinic uuid,p_uid uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_paid integer; v_held integer; v_cap integer; v_state text; existing_offer text; prior boolean;
begin
 if not private.workspace_management_authorized(p_clinic,p_uid)
  or not exists(select 1 from auth.users where id=p_uid and email_confirmed_at is not null)
 then return jsonb_build_object('eligible',false,'status','not_authorized');end if;
 if not exists(select 1 from private.paid_launch_policy where singleton and enabled)
  or not exists(select 1 from private.paid_launch_stripe_policy where singleton and enabled)
  or not exists(select 1 from public.subscription_plans where published and code<>'free')
 then return jsonb_build_object('eligible',false,'status','disabled');end if;
 if exists(select 1 from private.launch_trial_claims c join public.subscription_grants g on g.id=c.grant_id
   where (c.account_id=p_uid or c.clinic_id=p_clinic) and g.ends_at>clock_timestamp()
   and not exists(select 1 from public.subscription_revocations v where v.grant_id=g.id))
 then return jsonb_build_object('eligible',false,'status','trial_active');end if;
 select exists(select 1 from public.subscription_payments p join public.subscription_requests q on q.id=p.request_id
   where p.clinic_id=p_clinic or q.requested_by=p_uid) into prior;
 if exists(select 1 from public.subscription_grants g where g.clinic_id=p_clinic and g.ends_at>clock_timestamp()
  and not exists(select 1 from public.subscription_revocations v where v.grant_id=g.id))
 then return jsonb_build_object('eligible',false,'status','existing_benefit');end if;
 select r.offer_type into existing_offer from private.paid_launch_reservations r where r.account_id=p_uid and r.clinic_id=p_clinic and r.state in ('reserved','bound');
 if found then return jsonb_build_object('eligible',true,'status','reserved','offer_type',existing_offer);end if;
 if exists(select 1 from private.paid_launch_reservations r where
   (r.clinic_id=p_clinic and r.state in ('reserved','bound','paid')) or
   (r.offer_type='launch' and r.account_id=p_uid and r.state in ('reserved','bound')))
 then return jsonb_build_object('eligible',false,'status','reservation_exists');end if;
 if prior then return jsonb_build_object('eligible',true,'status','regular_ready','offer_type','regular');end if;
 select paid_launch_policy.cap into v_cap from private.paid_launch_policy where singleton;
 select count(*) filter(where r.state in ('paid','ended')), count(*) filter(where r.state<>'released')
 into v_paid,v_held from private.paid_launch_reservations r where r.offer_type='launch';
 v_state=case when v_paid>=v_cap then 'regular_ready' when v_held>=v_cap then 'capacity_pending' else 'ready' end;
 return jsonb_build_object('eligible',v_state in ('ready','regular_ready'),'status',v_state,'offer_type',
    case v_state when 'ready' then 'launch' when 'regular_ready' then 'regular' else null end);
end$$;
revoke all on function private.launch_checkout_status(uuid,uuid) from public,anon,authenticated,service_role;

-- Minimal risk inbox: records verified Stripe risk signal and canonical charge
-- binding, no PII, no raw webhook, no customer notes, no auto refund/revocation.
create table private.paid_launch_stripe_risk_events(
 event_id text primary key check(event_id~'^evt_[A-Za-z0-9_]+$'),
 event_type text not null check(event_type in ('charge.refunded','charge.dispute.created','radar.early_fraud_warning.created')),
 provider_object_id text not null,
 charge_id text not null references private.paid_launch_stripe_receipts(charge_id),
 reservation_id uuid not null references private.paid_launch_reservations(id),
 amount_refunded bigint not null check(amount_refunded>=0),
 disputed boolean not null,
 state text not null default 'pending_review' check(state in ('pending_review','reviewed')),
 recorded_at timestamptz not null default clock_timestamp()
);
alter table private.paid_launch_stripe_risk_events enable row level security;
revoke all on private.paid_launch_stripe_risk_events from public,anon,authenticated,service_role;
create index paid_launch_risk_pending on private.paid_launch_stripe_risk_events(reservation_id) where state='pending_review';

create function public.paid_launch_stripe_charge_lookup(p_charge text,p_account text,p_live boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare out_row jsonb;
begin
 perform private.paid_launch_stripe_guard(p_account,p_live);
 select jsonb_build_object('reservation',r.id,'customer',r.provider_customer,'subscription',r.provider_subscription,
  'intent',x.intent_id,'charge',x.charge_id,'amount',r.launch_amount,'currency','mxn')
 into out_row from private.paid_launch_stripe_receipts x join private.paid_launch_reservations r on r.id=x.reservation_id
 where x.charge_id=p_charge and r.provider_account=p_account and r.provider_livemode=false;
 return out_row;
end$$;

create function public.paid_launch_stripe_record_risk(p_event text,p_type text,p_object text,p_charge text,
 p_account text,p_live boolean,p_intent text,p_customer text,p_amount bigint,p_refunded bigint,p_disputed boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare c private.paid_launch_reservations; x private.paid_launch_stripe_receipts; existing private.paid_launch_stripe_risk_events;
begin
 perform private.paid_launch_stripe_guard(p_account,p_live);
 if coalesce(p_event,'') !~ '^evt_[A-Za-z0-9_]+$' or p_type is null or p_object is null
  or not ((p_type='charge.refunded' and p_object=p_charge) or (p_type='charge.dispute.created' and p_object~'^dp_[A-Za-z0-9_]+$')
    or (p_type='radar.early_fraud_warning.created' and p_object~'^issfr_[A-Za-z0-9_]+$'))
  or p_refunded is null or p_refunded<0 or p_amount is null or p_refunded>p_amount or p_disputed is null
  or (p_type='charge.refunded' and p_refunded=0)
 then raise exception 'paid_launch_risk_invalid';end if;
 select * into x from private.paid_launch_stripe_receipts where charge_id=p_charge;
 if not found then raise exception 'paid_launch_risk_unmatched_charge';end if;
 select * into c from private.paid_launch_reservations where id=x.reservation_id for update;
 if not found or c.provider_account is distinct from p_account or c.provider_livemode is distinct from false
  or c.provider_customer is distinct from p_customer or x.intent_id is distinct from p_intent
  or c.launch_amount is distinct from p_amount
 then raise exception 'paid_launch_risk_binding_conflict';end if;
 select * into existing from private.paid_launch_stripe_risk_events where event_id=p_event;
 if found then
  if existing.event_type<>p_type or existing.provider_object_id<>p_object or existing.charge_id<>p_charge
   or existing.reservation_id<>c.id then raise exception 'paid_launch_risk_replay_conflict';end if;
  return jsonb_build_object('status',existing.state,'event',p_event);
 end if;
 insert into private.paid_launch_stripe_risk_events(event_id,event_type,provider_object_id,charge_id,reservation_id,amount_refunded,disputed)
 values(p_event,p_type,p_object,p_charge,c.id,p_refunded,p_disputed);
 return jsonb_build_object('status','pending_review','event',p_event);
end$$;

create or replace function public.launch_trial_start(p_clinic uuid,p_plan text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid := auth.uid(); w public.account_workspaces;
 policy private.launch_trial_policy; existing private.launch_trial_claims;
 v_grant uuid; v_start timestamptz; v_days integer;
begin
 if uid is null or not exists(select 1 from auth.users u where u.id=uid and u.email_confirmed_at is not null)
 then raise exception 'verified_account_required';end if;
 if not private.workspace_management_authorized(p_clinic,uid) then raise exception 'workspace_manage_required';end if;
 select * into w from public.account_workspaces where clinic_id=p_clinic for share;
 if not found or p_plan is null or not ((w.kind='personal' and w.owner_id=uid and p_plan='individual_complete') or (w.kind='clinic' and p_plan='clinic'))
 then raise exception 'trial_workspace_mismatch';end if;
 perform private.launch_admission_lock();
 -- Global lock serializes claims and quota. Durable unique account/workspace keys.
 select * into policy from private.launch_trial_policy where singleton for update;
 select * into existing from private.launch_trial_claims c where c.clinic_id=p_clinic;
 if found then
   if existing.account_id<>uid then raise exception 'workspace_trial_used';end if;
   if not exists(select 1 from public.subscription_grants g where g.id=existing.grant_id and g.plan_code=p_plan)
   then raise exception 'workspace_trial_used';end if;
   return (select jsonb_build_object('grant_id',g.id,'plan_code',g.plan_code,'starts_at',g.starts_at,'ends_at',g.ends_at,'days',existing.days)
      from public.subscription_grants g where g.id=existing.grant_id);
 end if;
 if exists(select 1 from private.launch_trial_claims c where c.account_id=uid) then raise exception 'account_trial_used';end if;
 if not coalesce(policy.enabled,false) then raise exception 'trial_disabled';end if;
 if exists(select 1 from private.paid_launch_reservations r where r.state<>'released' and (r.clinic_id=p_clinic or r.account_id=uid))
 or exists(select 1 from public.subscription_payments p join public.subscription_requests q on q.id=p.request_id where p.clinic_id=p_clinic or q.requested_by=uid)
 then raise exception 'trial_paid_checkout_or_history';end if;
 if exists(select 1 from public.subscription_grants g where g.clinic_id=p_clinic and g.ends_at>clock_timestamp()
   and not exists(select 1 from public.subscription_revocations r where r.grant_id=g.id))
 then raise exception 'workspace_has_benefit';end if;
 v_start=clock_timestamp();
 v_days=case when policy.launch_used<policy.launch_cap then 30 else 15 end;
 if v_days=30 then
   update private.launch_trial_policy set launch_used=launch_used+1 where singleton;
 end if;
 insert into public.subscription_grants(clinic_id,plan_code,source,starts_at,ends_at,reference)
 values(p_clinic,p_plan,'trial',v_start,v_start+v_days*interval '24 hours','launch-trial:'||p_clinic::text) returning id into v_grant;
 insert into private.launch_trial_claims(account_id,clinic_id,grant_id,days) values(uid,p_clinic,v_grant,v_days);
 return jsonb_build_object('grant_id',v_grant,'plan_code',p_plan,'starts_at',v_start,'ends_at',v_start+v_days*interval '24 hours','days',v_days);
end$$;

create or replace function private.launch_trial_status(p_clinic uuid,p_uid uuid) returns jsonb
language sql stable security definer set search_path='' as $$
select jsonb_build_object('eligible',
   coalesce((select enabled from private.launch_trial_policy where singleton),false)
   and private.workspace_management_authorized(p_clinic,p_uid)
   and exists(select 1 from auth.users u where u.id=p_uid and u.email_confirmed_at is not null)
   and exists(select 1 from public.account_workspaces w where w.clinic_id=p_clinic
       and (w.kind='clinic' or (w.kind='personal' and w.owner_id=p_uid)))
   and not exists(select 1 from private.launch_trial_claims c where c.clinic_id=p_clinic or c.account_id=p_uid)
   and not exists(select 1 from private.paid_launch_reservations r where r.state<>'released' and (r.clinic_id=p_clinic or r.account_id=p_uid))
   and not exists(select 1 from public.subscription_payments p join public.subscription_requests q on q.id=p.request_id where p.clinic_id=p_clinic or q.requested_by=p_uid)
   and not exists(select 1 from public.subscription_grants g where g.clinic_id=p_clinic and g.ends_at>clock_timestamp()
       and not exists(select 1 from public.subscription_revocations r where r.grant_id=g.id)),
   'plan_code',(select case kind when 'personal' then 'individual_complete' when 'clinic' then 'clinic' end
       from public.account_workspaces where clinic_id=p_clinic),
   'claim',(select jsonb_build_object('days',c.days,'plan_code',g.plan_code,'ends_at',g.ends_at,
      'active',g.starts_at<=clock_timestamp() and g.ends_at>clock_timestamp() and not exists(select 1 from public.subscription_revocations r where r.grant_id=g.id))
      from private.launch_trial_claims c join public.subscription_grants g on g.id=c.grant_id where c.clinic_id=p_clinic)
 );
$$;

CREATE OR REPLACE FUNCTION public.plan_dashboard(p_clinic uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p public.subscription_plans;manager boolean;
begin
 if not private.has_clinic_role(p_clinic) then raise exception 'access_denied';end if;
 manager=private.workspace_management_authorized(p_clinic,auth.uid());
 p=private.plan_for(p_clinic);
 return jsonb_build_object(
  'can_manage',manager,
  'workspace',(select to_jsonb(w) from public.account_workspaces w where clinic_id=p_clinic),
  'effective',to_jsonb(p),
  'plans',(select jsonb_agg(to_jsonb(x) order by monthly_cents) from public.subscription_plans x),
  'grants',(select coalesce(jsonb_agg(to_jsonb(g)||jsonb_build_object('revoked',exists(select 1 from public.subscription_revocations r where r.grant_id=g.id))),'[]') from public.subscription_grants g where clinic_id=p_clinic),
  'requests',(select coalesce(jsonb_agg(to_jsonb(r) order by created_at desc),'[]') from public.subscription_requests r where clinic_id=p_clinic and (requested_by=auth.uid() or manager)),
  'usage_bytes',(select bytes::text from private.workspace_usage where clinic_id=p_clinic),
  'patients',(select count(*) from public.vet_patients where clinic_id=p_clinic),
  'reward_points',(select coalesce(sum(points),0)::text from public.reward_credits where user_id=auth.uid()),
  'offer_catalog_version',2,
  'launch_trial',private.launch_trial_status(p_clinic,auth.uid()),
  'launch_checkout',private.launch_checkout_status(p_clinic,auth.uid()),
  'launch_offers',(select jsonb_agg(to_jsonb(o) order by launch_monthly_cents) from private.subscription_offers_v2 o),
  'extension_offers',(select jsonb_agg(to_jsonb(x) order by code) from private.subscription_extensions_v2 x),
  'billing_enabled',exists(select 1 from public.subscription_plans where published and code<>'free'),
  'reward_enabled',coalesce((select enabled from private.reward_policy where id=true),false)
 );
end$function$;

create or replace function public.paid_launch_stripe_reserve(p_request uuid,p_actor uuid,p_account text,p_live boolean)
returns jsonb language plpgsql security definer set search_path='' as $$
declare c private.paid_launch_reservations;
begin
 perform private.paid_launch_stripe_guard(p_account,p_live);
 perform private.launch_admission_lock();
 if exists(select 1 from private.launch_trial_claims tc join public.subscription_grants g on g.id=tc.grant_id
   join public.subscription_requests q on q.id=p_request
   where (tc.account_id=p_actor or tc.clinic_id=q.clinic_id) and g.ends_at>clock_timestamp()
   and not exists(select 1 from public.subscription_revocations v where v.grant_id=g.id))
 then raise exception 'free_trial_no_automatic_charge';end if;
 -- Double-check active benefits in the transaction, not only in gateway. All
 -- non-subscription benefits, including #312 trial after reconciliation, block.
 if exists(select 1 from public.subscription_requests r join public.subscription_grants g on g.clinic_id=r.clinic_id
    where r.id=p_request and g.ends_at>clock_timestamp() and not exists(
     select 1 from public.subscription_revocations v where v.grant_id=g.id
    )) then raise exception 'paid_launch_benefit_active';end if;
 c:=private.paid_launch_reserve(p_request,p_actor);
 select * into c from private.paid_launch_reservations where id=c.id for update;
 if c.provider_account is null and c.state='reserved' then
   update private.paid_launch_reservations set provider_account=p_account,provider_livemode=false
     where id=c.id returning * into c;
 elsif c.provider_account is distinct from p_account or c.provider_livemode is distinct from false
 then raise exception 'paid_launch_wrong_account_binding';end if;
 return to_jsonb(c);
end$$;

create or replace function public.paid_launch_stripe_invoice(
 p_id uuid,p_account text,p_live boolean,p_session text,p_customer text,p_price text,p_subscription text,
 p_invoice text,p_event text,p_amount bigint,p_currency text,p_start timestamptz,p_end timestamptz,
 p_reason text,p_intent text,p_charge text)
returns uuid language plpgsql security definer set search_path='' as $$
declare c private.paid_launch_reservations; old public.subscription_payments;
 receipt private.paid_launch_stripe_receipts; v_id uuid; v_grant uuid; latest_end timestamptz;
begin
 perform private.paid_launch_stripe_guard(p_account,p_live);
 if coalesce(p_session,'') !~ '^cs_test_[A-Za-z0-9_]+$'
  or coalesce(p_subscription,'') !~ '^sub_[A-Za-z0-9_]+$'
  or coalesce(p_invoice,'') !~ '^in_[A-Za-z0-9_]+$'
  or coalesce(p_event,'') !~ '^evt_[A-Za-z0-9_]+$'
  or coalesce(p_intent,'') !~ '^pi_[A-Za-z0-9_]+$'
  or coalesce(p_charge,'') !~ '^ch_[A-Za-z0-9_]+$'
  or p_reason is null or p_reason not in ('subscription_create','subscription_cycle')
  or p_currency is distinct from 'mxn' or p_amount is null or p_amount<=0
  or p_start is null or p_end is null or p_end<=p_start
 then raise exception 'paid_launch_invoice_invalid';end if;
 select * into c from private.paid_launch_reservations where id=p_id for update;
 if not found or c.provider_account is distinct from p_account or c.provider_livemode is distinct from false
  or c.provider_session is distinct from p_session or c.provider_customer is distinct from p_customer
  or c.provider_price is distinct from p_price or c.launch_amount is distinct from p_amount
 then raise exception 'paid_launch_invoice_binding_conflict';end if;
 -- Compare exact invoice identities on retry even after cancellation. Event IDs
 -- for the same invoice may differ (invoice.paid / checkout.session.completed).
 -- An event ID already associated with a different invoice cannot be replayed.
 if exists(select 1 from public.subscription_payments p where event_id=p_event and invoice_id<>p_invoice)
 then raise exception 'paid_launch_event_reference_conflict';end if;
 select * into old from public.subscription_payments where invoice_id=p_invoice;
 if found then
  select * into receipt from private.paid_launch_stripe_receipts where invoice_id=p_invoice;
  if not found or receipt.reservation_id<>p_id or receipt.intent_id<>p_intent or receipt.charge_id<>p_charge
   or receipt.reason<>p_reason or old.clinic_id<>c.clinic_id or old.request_id<>c.request_id
   or old.subscription_id<>p_subscription or old.amount_cents<>p_amount
   or old.currency<>p_currency or old.period_start<>p_start or old.period_end<>p_end
  then raise exception 'paid_launch_invoice_reference_conflict';end if;
  return old.id;
 end if;
 if exists(select 1 from private.paid_launch_stripe_risk_events where reservation_id=p_id and state='pending_review')
 then raise exception 'paid_launch_risk_review_pending';end if;
 if p_end<=clock_timestamp() or p_start>clock_timestamp()+interval '10 minutes'
 then raise exception 'paid_launch_invoice_period_not_current';end if;
 if c.state='bound' then
  if p_reason<>'subscription_create' or (c.offer_type='launch' and exists(select 1 from public.subscription_payments where clinic_id=c.clinic_id))
   then raise exception 'paid_launch_initial_invoice_expected';end if;
  c:=private.paid_launch_confirm(p_id,p_session,p_customer,p_price,p_subscription,p_invoice,p_event,p_amount,p_currency);
 elsif c.state='paid' then
  if p_reason<>'subscription_cycle' or not private.paid_launch_renewal_matches(p_subscription,p_customer,p_price,p_amount,p_currency)
   or c.provider_subscription is distinct from p_subscription
  then raise exception 'paid_launch_renewal_binding_conflict';end if;
  select max(p.period_end) into latest_end from public.subscription_payments p
   join private.paid_launch_stripe_receipts r on r.invoice_id=p.invoice_id where r.reservation_id=c.id;
  if latest_end is distinct from p_start then raise exception 'paid_launch_renewal_period_conflict';end if;
 else raise exception 'paid_launch_terminal_no_grant';end if;
 -- Crucial: original request.price_cents remains regular and immutable. The
 -- discounted payment is validated against the frozen reservation instead.
 -- No other entitlement, clinic role, professional approval or clinical
 -- settings change as a result of paying.
 insert into public.subscription_payments(clinic_id,request_id,provider,invoice_id,subscription_id,event_id,amount_cents,currency,period_start,period_end)
 values(c.clinic_id,c.request_id,'stripe',p_invoice,p_subscription,p_event,p_amount,p_currency,p_start,p_end)
 returning id into v_id;
 insert into public.subscription_grants(clinic_id,plan_code,source,starts_at,ends_at,reference)
 values(c.clinic_id,c.plan_code,'subscription',p_start,p_end,'stripe:invoice:'||p_invoice)
 returning id into v_grant;
 insert into private.paid_launch_stripe_receipts(invoice_id,reservation_id,intent_id,charge_id,reason,grant_id)
 values(p_invoice,c.id,p_intent,p_charge,p_reason,v_grant);
 return v_id;
end$$;

create function private.paid_launch_regular_reserve(p_request uuid,p_actor uuid)
returns private.paid_launch_reservations language plpgsql set search_path='' as $$
declare q public.subscription_requests;plan public.subscription_plans; policy private.paid_launch_policy;
 c private.paid_launch_reservations;v_paid integer;v_held integer;prior boolean;
begin
 select * into q from public.subscription_requests where id=p_request;
 if not found or q.requested_by is distinct from p_actor
  or not exists(select 1 from auth.users u where u.id=p_actor and u.email_confirmed_at is not null)
  or not private.workspace_management_authorized(q.clinic_id,p_actor)
 then raise exception 'paid_launch_owner_required';end if;
 if not exists(select 1 from public.account_workspaces w where w.clinic_id=q.clinic_id and
  ((w.kind='personal' and w.owner_id=p_actor and q.plan_code in ('individual','individual_complete')) or
   (w.kind='clinic' and q.plan_code='clinic')))
 then raise exception 'paid_launch_workspace_mismatch';end if;
 select * into policy from private.paid_launch_policy where singleton for update;
 if not coalesce(policy.enabled,false) then raise exception 'paid_launch_disabled';end if;
 select * into c from private.paid_launch_reservations where request_id=p_request;
 if found then
  if c.offer_type<>'regular' then raise exception 'paid_launch_offer_conflict';end if;
  return c;
 end if;
 if exists(select 1 from private.paid_launch_reservations r where r.clinic_id=q.clinic_id and r.state in ('reserved','bound','paid'))
 then raise exception 'paid_launch_workspace_checkout_pending';end if;
 if exists(select 1 from private.paid_launch_reservations r where r.offer_type='launch' and r.state in ('reserved','bound')
   and r.account_id=p_actor) then raise exception 'paid_launch_workspace_checkout_pending';end if;
 select exists(select 1 from public.subscription_payments p join public.subscription_requests req on req.id=p.request_id
  where p.clinic_id=q.clinic_id or req.requested_by=p_actor) into prior;
 select count(*) filter(where r.state in ('paid','ended')),count(*) filter(where r.state<>'released')
 into v_paid,v_held from private.paid_launch_reservations r where r.offer_type='launch';
 if not prior and v_paid<policy.cap then
  if v_held>=policy.cap then raise exception 'paid_launch_capacity_pending';end if;
  raise exception 'paid_launch_offer_available';
 end if;
 select * into plan from public.subscription_plans where code=q.plan_code and published and version=q.plan_version;
 if not found or q.price_cents<=0 or q.price_cents<>(case q.period when 'annual' then plan.annual_cents else plan.monthly_cents end)
 then raise exception 'paid_launch_stale_quote';end if;
 insert into private.paid_launch_reservations(request_id,account_id,clinic_id,plan_code,period,version,launch_amount,regular_amount,offer_type)
 values(q.id,p_actor,q.clinic_id,q.plan_code,q.period,q.plan_version,q.price_cents,q.price_cents,'regular') returning * into c;
 return c;
end$$;
revoke all on function private.paid_launch_regular_reserve(uuid,uuid) from public,anon,authenticated,service_role;

-- Preferred gateway entry: explicit offer selection; no automatic regular
-- price when pending or exhausted. Legacy four-argument candidate remains
-- launch-only and gated by the same lock.
create function public.paid_launch_stripe_reserve_offer(p_request uuid,p_actor uuid,p_account text,p_live boolean,p_offer text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare c private.paid_launch_reservations;
begin
 if p_offer='launch' then return public.paid_launch_stripe_reserve(p_request,p_actor,p_account,p_live);end if;
 if p_offer is distinct from 'regular' then raise exception 'paid_launch_offer_conflict';end if;
 perform private.paid_launch_stripe_guard(p_account,p_live);
 perform private.launch_admission_lock();
 if exists(select 1 from private.launch_trial_claims tc join public.subscription_grants g on g.id=tc.grant_id
   join public.subscription_requests q on q.id=p_request
   where (tc.account_id=p_actor or tc.clinic_id=q.clinic_id) and g.ends_at>clock_timestamp()
   and not exists(select 1 from public.subscription_revocations v where v.grant_id=g.id))
 then raise exception 'free_trial_no_automatic_charge';end if;
 if exists(select 1 from public.subscription_requests q join public.subscription_grants g on g.clinic_id=q.clinic_id
   where q.id=p_request and g.ends_at>clock_timestamp() and not exists(
    select 1 from public.subscription_revocations v where v.grant_id=g.id))
 then raise exception 'paid_launch_benefit_active';end if;
 c:=private.paid_launch_regular_reserve(p_request,p_actor);
 select * into c from private.paid_launch_reservations where id=c.id for update;
 if c.provider_account is null and c.state='reserved' then
   update private.paid_launch_reservations set provider_account=p_account,provider_livemode=false where id=c.id returning * into c;
 elsif c.provider_account is distinct from p_account or c.provider_livemode is distinct from false
 then raise exception 'paid_launch_wrong_account_binding';end if;
 return to_jsonb(c);
end$$;
revoke all on function public.paid_launch_stripe_reserve_offer(uuid,uuid,text,boolean,text) from public,anon,authenticated,service_role;
grant execute on function public.paid_launch_stripe_reserve_offer(uuid,uuid,text,boolean,text) to service_role;

-- The invoker-only #314 functions are now SECURITY DEFINER for the trusted
-- Edge service role, with pinned empty search_path and policy guard. RLS and
-- all private tables remain inaccessible directly; authenticated clients can
-- only request a plan, read their own quote and invoke the guarded Edge route.
alter function public.paid_launch_stripe_find(text,text,boolean) security definer;
alter function public.paid_launch_stripe_bind(uuid,text,boolean,text,text,text) security definer;
alter function public.paid_launch_stripe_has_invoice(text,uuid,text,boolean) security definer;
alter function public.paid_launch_stripe_terminal(uuid,text,boolean,text,text,text) security definer;
revoke all on function public.paid_launch_stripe_reserve(uuid,uuid,text,boolean),
 public.paid_launch_stripe_find(text,text,boolean),
 public.paid_launch_stripe_bind(uuid,text,boolean,text,text,text),
 public.paid_launch_stripe_has_invoice(text,uuid,text,boolean),
 public.paid_launch_stripe_invoice(uuid,text,boolean,text,text,text,text,text,text,bigint,text,timestamptz,timestamptz,text,text,text),
 public.paid_launch_stripe_terminal(uuid,text,boolean,text,text,text),
 public.paid_launch_stripe_charge_lookup(text,text,boolean),
 public.paid_launch_stripe_record_risk(text,text,text,text,text,boolean,text,text,bigint,bigint,boolean)
 from public,anon,authenticated,service_role;
grant execute on function public.paid_launch_stripe_reserve(uuid,uuid,text,boolean),
 public.paid_launch_stripe_find(text,text,boolean),
 public.paid_launch_stripe_bind(uuid,text,boolean,text,text,text),
 public.paid_launch_stripe_has_invoice(text,uuid,text,boolean),
 public.paid_launch_stripe_invoice(uuid,text,boolean,text,text,text,text,text,text,bigint,text,timestamptz,timestamptz,text,text,text),
 public.paid_launch_stripe_terminal(uuid,text,boolean,text,text,text),
 public.paid_launch_stripe_charge_lookup(text,text,boolean),
 public.paid_launch_stripe_record_risk(text,text,text,text,text,boolean,text,text,bigint,bigint,boolean)
 to service_role;
-- Existing metadata-only legacy writer is deliberately NOT routed or granted
-- to the new Edge handler. Keep legacy grants intact; deployment requires a
-- separate preflight confirming no legacy callers before revoking old execute.
commit;
