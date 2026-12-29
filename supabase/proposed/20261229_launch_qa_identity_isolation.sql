-- QA-only isolation for shared Pruebas. Do not apply to production.
begin;
do $$begin
 if to_regclass('private.launch_admission_mutex') is null
 or exists(select 1 from private.launch_trial_policy where enabled or launch_used<>0)
 or exists(select 1 from private.paid_launch_policy where enabled)
 or exists(select 1 from private.paid_launch_stripe_policy where enabled or stripe_account is not null)
 or exists(select 1 from public.subscription_plans where published)
 or exists(select 1 from private.launch_trial_claims)
 or exists(select 1 from private.paid_launch_reservations)
 or exists(select 1 from public.subscription_payments)
 then raise exception 'qa_identity_isolation_requires_disabled_empty_reconciliation';end if;
end$$;
-- No permitted pair is inserted by migration, no flag is enabled.
-- Admin must deliberately provision synthetic user AND workspace, then set a
-- short-lived allowance. Never use an existing beta workspace.
create table private.launch_qa_identity_allowlist(
 account_id uuid not null,
 clinic_id uuid not null,
 created_at timestamptz not null default clock_timestamp(),
 expires_at timestamptz not null default (clock_timestamp()+interval '24 hours'),
 primary key(account_id,clinic_id),
 check(expires_at>created_at and expires_at<=created_at+interval '48 hours')
);
alter table private.launch_qa_identity_allowlist enable row level security;
revoke all on table private.launch_qa_identity_allowlist from public,anon,authenticated,service_role;
create function private.launch_qa_allowed(p_clinic uuid,p_uid uuid) returns boolean
language sql stable security definer set search_path='' as $$
select exists(select 1 from private.launch_qa_identity_allowlist a
 join auth.users u on u.id=a.account_id and u.email_confirmed_at is not null
 join public.account_workspaces w on w.clinic_id=a.clinic_id
 where a.account_id=p_uid and a.clinic_id=p_clinic and a.expires_at>statement_timestamp()
 and private.workspace_management_authorized(p_clinic,p_uid)
 and not exists(select 1 from public.subscription_plans where published));
$$;
revoke all on function private.launch_qa_allowed(uuid,uuid) from public,anon,authenticated,service_role;
-- No real paid catalog publication needed. Unpublished plans remain
-- unchanged in storage; only an allowlisted dashboard projects QA flags.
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
 if not private.launch_qa_allowed(r.clinic_id,p_actor) then raise exception 'launch_qa_identity_required';end if;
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
 select * into plan from public.subscription_plans where code=r.plan_code and not published and version=r.plan_version;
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

create or replace function private.paid_launch_regular_reserve(p_request uuid,p_actor uuid)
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
 if not private.launch_qa_allowed(q.clinic_id,p_actor) then raise exception 'launch_qa_identity_required';end if;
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
 select * into plan from public.subscription_plans where code=q.plan_code and not published and version=q.plan_version;
 if not found or q.price_cents<=0 or q.price_cents<>(case q.period when 'annual' then plan.annual_cents else plan.monthly_cents end)
 then raise exception 'paid_launch_stale_quote';end if;
 insert into private.paid_launch_reservations(request_id,account_id,clinic_id,plan_code,period,version,launch_amount,regular_amount,offer_type)
 values(q.id,p_actor,q.clinic_id,q.plan_code,q.period,q.plan_version,q.price_cents,q.price_cents,'regular') returning * into c;
 return c;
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
 if not private.launch_qa_allowed(p_clinic,uid) then raise exception 'launch_qa_identity_required';end if;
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
   private.launch_qa_allowed(p_clinic,p_uid) and coalesce((select enabled from private.launch_trial_policy where singleton),false)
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

create or replace function private.launch_checkout_status(p_clinic uuid,p_uid uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_paid integer; v_held integer; v_cap integer; v_state text; existing_offer text; prior boolean;
begin
 if not private.workspace_management_authorized(p_clinic,p_uid)
  or not exists(select 1 from auth.users where id=p_uid and email_confirmed_at is not null)
 then return jsonb_build_object('eligible',false,'status','not_authorized');end if;
 if not private.launch_qa_allowed(p_clinic,p_uid) then return jsonb_build_object('eligible',false,'status','disabled');end if;
 if not exists(select 1 from private.paid_launch_policy where singleton and enabled)
  or not exists(select 1 from private.paid_launch_stripe_policy where singleton and enabled)
  or not exists(select 1 from public.subscription_plans where not published and code<>'free')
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
  'plans',(select jsonb_agg(to_jsonb(x)||jsonb_build_object('published', private.launch_qa_allowed(p_clinic,auth.uid()) and x.code<>'free' and exists(select 1 from private.paid_launch_policy where singleton and enabled) and exists(select 1 from private.paid_launch_stripe_policy where singleton and enabled)) order by monthly_cents) from public.subscription_plans x),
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
  'billing_enabled',private.launch_qa_allowed(p_clinic,auth.uid()) and exists(select 1 from private.paid_launch_policy where singleton and enabled) and exists(select 1 from private.paid_launch_stripe_policy where singleton and enabled),
  'reward_enabled',coalesce((select enabled from private.reward_policy where id=true),false)
 );
end$function$;

CREATE OR REPLACE FUNCTION public.billing_request_read(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.subscription_requests;
begin
 select * into r from public.subscription_requests where id=p_id;
 if not found or r.requested_by<>auth.uid() or not private.workspace_management_authorized(r.clinic_id,auth.uid()) then raise exception 'owner_required';end if;
 if not private.launch_qa_allowed(r.clinic_id,auth.uid()) or not exists(select 1 from private.paid_launch_policy where singleton and enabled) or not exists(select 1 from private.paid_launch_stripe_policy where singleton and enabled) or not exists(select 1 from public.subscription_plans where code=r.plan_code and not published) then raise exception 'pricing_not_published';end if;
 if not exists(select 1 from public.subscription_plans p where p.code=r.plan_code
    and p.version=r.plan_version and r.price_cents=case r.period when 'annual' then p.annual_cents else p.monthly_cents end)
 then raise exception 'stale_plan_quote';end if;
 if exists(select 1 from public.subscription_grants g where g.clinic_id=r.clinic_id and source='subscription' and ends_at>clock_timestamp() and not exists(select 1 from public.subscription_revocations x where x.grant_id=g.id)) then raise exception 'subscription_already_active_manage_provider';end if;
 return to_jsonb(r)||jsonb_build_object('trial_until',(select max(ends_at) from public.subscription_grants g where g.clinic_id=r.clinic_id and g.plan_code=r.plan_code and source<>'subscription' and ends_at>clock_timestamp() and not exists(select 1 from public.subscription_revocations x where x.grant_id=g.id)));
end$function$;
commit;
