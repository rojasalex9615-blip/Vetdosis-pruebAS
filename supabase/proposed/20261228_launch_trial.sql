-- PROPOSED only, dependent on tested catalog v2 (#303). No live changes.
begin;
do $$begin
 if not exists(select 1 from public.subscription_plans where code='individual_complete' and version=2 and not team)
 or not exists(select 1 from public.subscription_plans where code='clinic' and version=2 and team)
 or not exists(select 1 from public.subscription_plans where code='free' and not team)
 then raise exception 'trial_requires_catalog_v2'; end if;
end$$;
alter table public.subscription_grants drop constraint subscription_grants_source_check;
alter table public.subscription_grants add constraint subscription_grants_source_check
 check(source in ('subscription','beta','gift','reward','migration','trial'));
create table private.launch_trial_policy(
 singleton boolean primary key default true check(singleton),
 enabled boolean not null default false,
 launch_cap integer not null default 50 check(launch_cap>=0),
 launch_used integer not null default 0 check(launch_used>=0 and launch_used<=launch_cap)
);
-- Ale confirmed first 50 trial activations (30 days); distinct from 100 paid launch prices. Disabled until reviewed deployment.
insert into private.launch_trial_policy(singleton) values(true);
create table private.launch_trial_claims(
 account_id uuid primary key,
 clinic_id uuid not null unique references public.clinics(id),
 grant_id uuid not null unique references public.subscription_grants(id),
 days integer not null check(days in (15,30)),
 claimed_at timestamptz not null default clock_timestamp()
);
alter table private.launch_trial_policy enable row level security;
alter table private.launch_trial_claims enable row level security;
revoke all on private.launch_trial_policy,private.launch_trial_claims from public,anon,authenticated,service_role;

create function public.launch_trial_start(p_clinic uuid,p_plan text) returns jsonb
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
revoke all on function public.launch_trial_start(uuid,text) from public,anon,service_role;
grant execute on function public.launch_trial_start(uuid,text) to authenticated;

-- Private status surfaced only inside authenticated plan_dashboard.
create function private.launch_trial_status(p_clinic uuid,p_uid uuid) returns jsonb
language sql stable security definer set search_path='' as $$
select jsonb_build_object('eligible',
   coalesce((select enabled from private.launch_trial_policy where singleton),false)
   and private.workspace_management_authorized(p_clinic,p_uid)
   and exists(select 1 from auth.users u where u.id=p_uid and u.email_confirmed_at is not null)
   and exists(select 1 from public.account_workspaces w where w.clinic_id=p_clinic
       and (w.kind='clinic' or (w.kind='personal' and w.owner_id=p_uid)))
   and not exists(select 1 from private.launch_trial_claims c where c.clinic_id=p_clinic or c.account_id=p_uid)
   and not exists(select 1 from public.subscription_grants g where g.clinic_id=p_clinic and g.ends_at>clock_timestamp()
       and not exists(select 1 from public.subscription_revocations r where r.grant_id=g.id)),
   'plan_code',(select case kind when 'personal' then 'individual_complete' when 'clinic' then 'clinic' end
       from public.account_workspaces where clinic_id=p_clinic),
   'claim',(select jsonb_build_object('days',c.days,'plan_code',g.plan_code,'ends_at',g.ends_at,
      'active',g.starts_at<=clock_timestamp() and g.ends_at>clock_timestamp() and not exists(select 1 from public.subscription_revocations r where r.grant_id=g.id))
      from private.launch_trial_claims c join public.subscription_grants g on g.id=c.grant_id where c.clinic_id=p_clinic)
 );
$$;
revoke all on function private.launch_trial_status(uuid,uuid) from public,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.plan_grant_server(p_clinic uuid, p_code text, p_source text, p_start timestamp with time zone, p_end timestamp with time zone, p_reference text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$declare v_id uuid;begin
 if p_source='trial' then raise exception 'trial_claim_adapter_required';end if;
 if p_source='subscription' then raise exception 'verified_payment_adapter_required';end if;
 if not exists(select 1 from public.account_workspaces where clinic_id=p_clinic and ((kind='personal' and p_code in ('individual','individual_complete')) or (kind='clinic' and p_code='clinic'))) then raise exception 'plan_workspace_mismatch';end if;
 insert into public.subscription_grants(clinic_id,plan_code,source,starts_at,ends_at,reference) values(p_clinic,p_code,p_source,p_start,p_end,p_reference) on conflict(reference) do nothing returning id into v_id;
 if v_id is null then select id into v_id from public.subscription_grants where reference=p_reference and clinic_id=p_clinic and plan_code=p_code and source=p_source and starts_at=p_start and ends_at=p_end;if v_id is null then raise exception 'grant_reference_conflict';end if;end if;
 return v_id;
end$function$;

-- Active standalone trial must not initiate Stripe's automatic recurring trial.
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
 if exists(select 1 from public.subscription_grants g where g.clinic_id=r.clinic_id and source='trial' and ends_at>clock_timestamp() and not exists(select 1 from public.subscription_revocations x where x.grant_id=g.id)) then raise exception 'free_trial_no_automatic_charge';end if;
 if not exists(select 1 from public.subscription_plans where code=r.plan_code and published) then raise exception 'pricing_not_published';end if;
 if not exists(select 1 from public.subscription_plans p where p.code=r.plan_code
    and p.version=r.plan_version and r.price_cents=case r.period when 'annual' then p.annual_cents else p.monthly_cents end)
 then raise exception 'stale_plan_quote';end if;
 if exists(select 1 from public.subscription_grants g where g.clinic_id=r.clinic_id and source='subscription' and ends_at>clock_timestamp() and not exists(select 1 from public.subscription_revocations x where x.grant_id=g.id)) then raise exception 'subscription_already_active_manage_provider';end if;
 return to_jsonb(r)||jsonb_build_object('trial_until',(select max(ends_at) from public.subscription_grants g where g.clinic_id=r.clinic_id and g.plan_code=r.plan_code and source not in ('subscription','trial') and ends_at>clock_timestamp() and not exists(select 1 from public.subscription_revocations x where x.grant_id=g.id)));
end$function$;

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
  'launch_offers',(select jsonb_agg(to_jsonb(o) order by launch_monthly_cents) from private.subscription_offers_v2 o),
  'extension_offers',(select jsonb_agg(to_jsonb(x) order by code) from private.subscription_extensions_v2 x),
  'billing_enabled',exists(select 1 from public.subscription_plans where published and code<>'free'),
  'reward_enabled',coalesce((select enabled from private.reward_policy where id=true),false)
 );
end$function$;

commit;