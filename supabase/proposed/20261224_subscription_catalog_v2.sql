-- DRAFT: never apply in production or to an account with existing paid requests.
-- Muse public offer @8b0ae6e and Ale 2026-12-24. No checkout is enabled.
begin;
lock table public.subscription_plans, public.subscription_requests,
    public.subscription_grants, public.subscription_payments in share row exclusive mode;
do $$
begin
 if (select count(*) from public.subscription_plans) <> 3
    or not exists(select 1 from public.subscription_plans where code='individual'
        and monthly_cents=19900 and annual_cents=199000 and patient_limit=5000
        and storage_bytes=2147483648 and not team and version=1 and not published)
    or not exists(select 1 from public.subscription_plans where code='clinic'
        and monthly_cents=79900 and annual_cents=799000 and team and version=1 and not published)
    or exists(select 1 from public.subscription_plans where published)
    or exists(select 1 from public.subscription_requests)
    or exists(select 1 from public.subscription_payments)
    or exists(select 1 from public.subscription_grants where plan_code='individual')
    or exists(select 1 from private.reward_policy where enabled)
 then raise exception 'plan_catalog_v2_requires_legacy_reconciliation'; end if;
end$$;

-- Regular amounts only in the existing request engine; launch is not a charge
-- nor an eligibility grant. Preserve all records and the clinic's legacy quota.
insert into public.subscription_plans(code,name,monthly_cents,annual_cents,patient_limit,storage_bytes,ai_daily,team,version,published)
 select 'individual_complete','Individual Completo',19900,199000,
        patient_limit,storage_bytes,ai_daily,false,2,false
 from public.subscription_plans where code='individual';
update public.subscription_plans
 set monthly_cents=9900,annual_cents=99000,patient_limit=500,
     storage_bytes=1073741824,version=2,published=false
 where code='individual';
update public.subscription_plans
 set monthly_cents=49900,annual_cents=499000,version=2,published=false
 where code='clinic';

-- Commercial catalog separate from actual entitlements and payment state.
create table private.subscription_offers_v2(
  plan_code text primary key references public.subscription_plans(code),
  launch_monthly_cents bigint not null check(launch_monthly_cents>0),
  launch_annual_cents bigint not null check(launch_annual_cents=launch_monthly_cents*10),
  launch_customer_cap integer not null check(launch_customer_cap=100),
  max_practice_areas integer not null check(max_practice_areas between 1 and 3)
);
insert into private.subscription_offers_v2 values
 ('individual',5000,50000,100,1),
 ('individual_complete',10000,100000,100,3),
 ('clinic',30000,300000,100,3);
create table private.subscription_extensions_v2(
  code text primary key,
  eligible_plans text[] not null,
  reference_monthly_cents bigint check(reference_monthly_cents>0),
  additional_areas integer not null check(additional_areas between 0 and 1),
  additional_patients integer not null check(additional_patients>=0),
  additional_storage_bytes bigint not null check(additional_storage_bytes>=0),
  published boolean not null default false check(not published)
);
-- Bundle price intentionally null until Ale approves it. Existing separate
-- add-ons kept; Complete also gets the storage option. Not purchasable yet.
insert into private.subscription_extensions_v2 values
 ('extra_area',array['individual'],5000,1,0,0,false),
 ('storage_1gb',array['individual','individual_complete'],3000,0,0,1073741824,false),
 ('patients_500',array['individual'],3000,0,500,0,false),
 ('individual_plus',array['individual'],null,1,0,1073741824,false);
alter table private.subscription_offers_v2 enable row level security;
alter table private.subscription_extensions_v2 enable row level security;
revoke all on private.subscription_offers_v2,private.subscription_extensions_v2 from public,anon,authenticated,service_role;

-- Preview projection only, inaccessible to clients; no effect on plan_for,
-- existing records, clinical roles or quotas. Future verified payment ledger
-- must issue scoped grants before application to entitlements.
create function private.plan_offer_projection_v2(p_code text,p_extensions text[],p_areas text[])
returns jsonb language plpgsql stable set search_path='' as $$
declare p public.subscription_plans;max_areas integer;extra private.subscription_extensions_v2;v_code text;
begin
 select * into p from public.subscription_plans where subscription_plans.code=p_code and version=2;
 if not found or p_extensions is null or p_areas is null
    or array_position(p_extensions,null) is not null
    or array_position(p_areas,null) is not null
    or cardinality(p_extensions)<>(select count(distinct x) from unnest(p_extensions) x)
    or cardinality(p_areas)<>(select count(distinct x) from unnest(p_areas) x)
 then raise exception 'invalid_offer';end if;
 select max_practice_areas into max_areas from private.subscription_offers_v2 where plan_code=p_code;
 if 'individual_plus'=any(p_extensions) and
    ('extra_area'=any(p_extensions) or 'storage_1gb'=any(p_extensions))
 then raise exception 'overlapping_extension';end if;
 foreach v_code in array p_extensions loop
   select * into extra from private.subscription_extensions_v2 e where e.code=v_code and p_code=any(e.eligible_plans);
   if not found then raise exception 'incompatible_extension';end if;
   max_areas=max_areas+extra.additional_areas;
   p.patient_limit=p.patient_limit+extra.additional_patients;
   p.storage_bytes=p.storage_bytes+extra.additional_storage_bytes;
 end loop;
 if max_areas>3 or cardinality(p_areas)>max_areas or
    exists(select 1 from unnest(p_areas) a where a not in ('small','exotic','production'))
 then raise exception 'practice_limit';end if;
 return jsonb_build_object('max_areas',max_areas,'patient_limit',p.patient_limit,
        'storage_bytes',p.storage_bytes,'team',p.team,
        'areas',case when max_areas=3 then to_jsonb(array['small','exotic','production']) else to_jsonb(p_areas) end);
end$$;
revoke all on function private.plan_offer_projection_v2(text,text[],text[]) from public,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION public.plan_request(p_clinic uuid, p_code text, p_period text, p_operation text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare p public.subscription_plans;v_id uuid;fp jsonb;
begin
 if not private.workspace_management_authorized(p_clinic,auth.uid()) then raise exception 'workspace_manage_required';end if;
 select * into p from public.subscription_plans where code=p_code and code<>'free';if not found then raise exception 'invalid_plan';end if;
 if private.personal_clinic(p_clinic)<>(p_code in ('individual','individual_complete')) then raise exception 'plan_workspace_mismatch';end if;
 if p_period not in ('monthly','annual') then raise exception 'invalid_period';end if;
 fp=jsonb_build_object('kind','plan_request','code',p_code,'period',p_period,'version',p.version);v_id=private.vet_receipt(p_clinic,p_operation,fp);if v_id is not null then return v_id;end if;
 insert into public.subscription_requests(clinic_id,requested_by,plan_code,period,price_cents,plan_version)
 values(p_clinic,auth.uid(),p_code,p_period,case when p_period='annual' then p.annual_cents else p.monthly_cents end,p.version)
 returning id into v_id;
 insert into private.vet_operation_receipts values(auth.uid(),p_clinic,p_operation,fp,v_id);
 return v_id;
end$function$;
CREATE OR REPLACE FUNCTION public.plan_grant_server(p_clinic uuid, p_code text, p_source text, p_start timestamp with time zone, p_end timestamp with time zone, p_reference text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$declare v_id uuid;begin
 if p_source='subscription' then raise exception 'verified_payment_adapter_required';end if;
 if not exists(select 1 from public.account_workspaces where clinic_id=p_clinic and ((kind='personal' and p_code in ('individual','individual_complete')) or (kind='clinic' and p_code='clinic'))) then raise exception 'plan_workspace_mismatch';end if;
 insert into public.subscription_grants(clinic_id,plan_code,source,starts_at,ends_at,reference) values(p_clinic,p_code,p_source,p_start,p_end,p_reference) on conflict(reference) do nothing returning id into v_id;
 if v_id is null then select id into v_id from public.subscription_grants where reference=p_reference and clinic_id=p_clinic and plan_code=p_code and source=p_source and starts_at=p_start and ends_at=p_end;if v_id is null then raise exception 'grant_reference_conflict';end if;end if;
 return v_id;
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
 if not exists(select 1 from public.subscription_plans where code=r.plan_code and published) then raise exception 'pricing_not_published';end if;
 if not exists(select 1 from public.subscription_plans p where p.code=r.plan_code
    and p.version=r.plan_version and r.price_cents=case r.period when 'annual' then p.annual_cents else p.monthly_cents end)
 then raise exception 'stale_plan_quote';end if;
 if exists(select 1 from public.subscription_grants g where g.clinic_id=r.clinic_id and source='subscription' and ends_at>clock_timestamp() and not exists(select 1 from public.subscription_revocations x where x.grant_id=g.id)) then raise exception 'subscription_already_active_manage_provider';end if;
 return to_jsonb(r)||jsonb_build_object('trial_until',(select max(ends_at) from public.subscription_grants g where g.clinic_id=r.clinic_id and g.plan_code=r.plan_code and source<>'subscription' and ends_at>clock_timestamp() and not exists(select 1 from public.subscription_revocations x where x.grant_id=g.id)));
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
  'launch_offers',(select jsonb_agg(to_jsonb(o) order by launch_monthly_cents) from private.subscription_offers_v2 o),
  'extension_offers',(select jsonb_agg(to_jsonb(x) order by code) from private.subscription_extensions_v2 x),
  'billing_enabled',exists(select 1 from public.subscription_plans where published and code<>'free'),
  'reward_enabled',coalesce((select enabled from private.reward_policy where id=true),false)
 );
end$function$;
-- CREATE OR REPLACE preserves existing function ownership and ACL.
-- Explicitly reassert privilege boundaries; no payment or plan activation.
revoke all on function public.plan_grant_server(uuid,text,text,timestamptz,timestamptz,text) from public,anon,authenticated;
grant execute on function public.plan_grant_server(uuid,text,text,timestamptz,timestamptz,text) to service_role;
revoke all on function public.plan_request(uuid,text,text,text),public.billing_request_read(uuid),public.plan_dashboard(uuid) from public,anon;
grant execute on function public.plan_request(uuid,text,text,text),public.billing_request_read(uuid),public.plan_dashboard(uuid) to authenticated;
commit;
