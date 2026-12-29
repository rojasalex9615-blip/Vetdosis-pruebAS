-- PROPOSED only, not an applied migration. No API, payment, subscription or grant activation.
-- Depends on catalog v2 (#303); independent of 50 free-trial slots.
begin;
do $$begin
 if to_regclass('private.subscription_offers_v2') is null then raise exception 'paid_launch_requires_catalog_v2';end if;
end$$;
create table private.paid_launch_policy(
 singleton boolean primary key default true check(singleton),
 enabled boolean not null default false,
 cap integer not null default 100 check(cap=100)
);
insert into private.paid_launch_policy(singleton) values(true);
create table private.paid_launch_reservations(
 id uuid primary key default gen_random_uuid(),
 request_id uuid not null unique references public.subscription_requests(id),
 account_id uuid not null,
 clinic_id uuid not null references public.clinics(id),
 plan_code text not null references public.subscription_plans(code),
 period text not null check(period in ('monthly','annual')),
 version integer not null,
 launch_amount bigint not null check(launch_amount>0),
 regular_amount bigint not null check(regular_amount>launch_amount),
 state text not null default 'reserved' check(state in ('reserved','bound','paid','ended','released')),
 provider_session text unique,
 provider_customer text,
 provider_price text,
 provider_subscription text unique,
 initial_invoice text unique,
 initial_event text unique,
 terminal_event text unique,
 created_at timestamptz not null default clock_timestamp(),
 check ((state in ('bound','paid','ended','released'))=(provider_session is not null)),
 check ((state in ('paid','ended'))=(provider_subscription is not null and initial_invoice is not null and initial_event is not null)),
 check ((state in ('ended','released'))=(terminal_event is not null)),
 check ((provider_session is null)=(provider_customer is null)),
 check ((provider_session is null)=(provider_price is null))
);
-- Canceled/ended paid slots remain permanently consumed; abandoned verified sessions may be recycled.
create unique index paid_launch_account_once on private.paid_launch_reservations(account_id) where state<>'released';
create unique index paid_launch_clinic_once on private.paid_launch_reservations(clinic_id) where state<>'released';
alter table private.paid_launch_policy enable row level security;
alter table private.paid_launch_reservations enable row level security;
revoke all on private.paid_launch_policy,private.paid_launch_reservations from public,anon,authenticated,service_role;

-- No application calls this function. Future verified gateway supplies authenticated actor,
-- calls only after billing/eligibility checks, and must separately obtain consent to purchase.
create function private.paid_launch_reserve(p_request uuid,p_actor uuid)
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
 if found then return claim;end if;
 if not coalesce(policy.enabled,false) then raise exception 'paid_launch_disabled';end if;
 if exists(select 1 from private.paid_launch_reservations c where c.state<>'released'
    and (c.account_id=p_actor or c.clinic_id=r.clinic_id)) then raise exception 'paid_launch_already_reserved_or_consumed';end if;
 if exists(select 1 from public.subscription_payments p join public.subscription_requests req on req.id=p.request_id
   where p.clinic_id=r.clinic_id or req.requested_by=p_actor)
 then raise exception 'previous_paid_subscription';end if;
 select * into plan from public.subscription_plans where code=r.plan_code and published and version=r.plan_version;
 if not found or r.price_cents<>(case r.period when 'annual' then plan.annual_cents else plan.monthly_cents end)
 then raise exception 'paid_launch_stale_quote';end if;
 select * into offer from private.subscription_offers_v2 where plan_code=r.plan_code;
 if not found or offer.launch_customer_cap<>policy.cap then raise exception 'paid_launch_missing_offer';end if;
 select count(*) filter(where state in ('paid','ended')),count(*) filter(where state<>'released')
 into v_paid,v_slots from private.paid_launch_reservations;
 if v_paid>=policy.cap then raise exception 'paid_launch_exhausted';end if;
 if v_slots>=policy.cap then raise exception 'paid_launch_capacity_pending';end if;
 insert into private.paid_launch_reservations(request_id,account_id,clinic_id,plan_code,period,version,launch_amount,regular_amount)
 values(r.id,p_actor,r.clinic_id,r.plan_code,r.period,r.plan_version,
   case r.period when 'annual' then offer.launch_annual_cents else offer.launch_monthly_cents end,r.price_cents)
 returning * into claim;
 return claim;
end$$;

-- Future gateway must use provider idempotency key paid-launch:<reservation_id>
-- and preconfigured recurring price ID verified against the frozen quote.
create function private.paid_launch_bind(p_id uuid,p_session text,p_customer text,p_price text)
returns private.paid_launch_reservations language plpgsql set search_path='' as $$
declare claim private.paid_launch_reservations;
begin
 if coalesce(p_session,'') !~ '^cs_[a-zA-Z0-9_]+$'
 or coalesce(p_customer,'') !~ '^cus_[a-zA-Z0-9_]+$'
 or coalesce(p_price,'') !~ '^price_[a-zA-Z0-9_]+$'
 then raise exception 'paid_launch_provider_reference_invalid';end if;
 select * into claim from private.paid_launch_reservations where id=p_id for update;
 if not found then raise exception 'paid_launch_not_found';end if;
 if claim.state='reserved' then
   update private.paid_launch_reservations set state='bound',provider_session=p_session,
      provider_customer=p_customer,provider_price=p_price where id=p_id returning * into claim;
 elsif claim.provider_session is distinct from p_session or claim.provider_customer is distinct from p_customer
   or claim.provider_price is distinct from p_price then raise exception 'paid_launch_provider_binding_conflict';
 end if;
 return claim;
end$$;

-- Trusted adapter only; a signed event by itself is insufficient. Verify session/subscription,
-- positive paid initial invoice, expected item/quantity/currency/price, and account/mode before calling.
-- Does NOT issue payment or grant.
create function private.paid_launch_confirm(p_id uuid,p_session text,p_customer text,p_price text,
 p_subscription text,p_invoice text,p_event text,p_amount bigint,p_currency text)
returns private.paid_launch_reservations language plpgsql set search_path='' as $$
declare claim private.paid_launch_reservations;
begin
 if coalesce(p_subscription,'') !~ '^sub_[a-zA-Z0-9_]+$' or coalesce(p_invoice,'') !~ '^in_[a-zA-Z0-9_]+$'
 or coalesce(p_event,'') !~ '^evt_[a-zA-Z0-9_]+$' then raise exception 'paid_launch_provider_reference_invalid';end if;
 select * into claim from private.paid_launch_reservations where id=p_id for update;
 if not found or claim.provider_session is distinct from p_session or claim.provider_customer is distinct from p_customer
 or claim.provider_price is distinct from p_price or claim.launch_amount is distinct from p_amount or p_currency is distinct from 'mxn'
 then raise exception 'paid_launch_invoice_mismatch';end if;
 if claim.state in ('paid','ended') then
   if claim.provider_subscription is distinct from p_subscription or claim.initial_invoice is distinct from p_invoice
   then raise exception 'paid_launch_invoice_conflict';end if;
   return claim;
 end if;
 if claim.state<>'bound' then raise exception 'paid_launch_invalid_state';end if;
 update private.paid_launch_reservations set state='paid',provider_subscription=p_subscription,
   initial_invoice=p_invoice,initial_event=p_event where id=p_id returning * into claim;
 return claim;
end$$;

-- This ONLY stores an externally verified terminal outcome. Do not use local timeout
-- or payment failure to release a slot. No terminal action on unbound/orphan sessions.
create function private.paid_launch_terminal(p_id uuid,p_provider_ref text,p_event text,p_outcome text)
returns private.paid_launch_reservations language plpgsql set search_path='' as $$
declare claim private.paid_launch_reservations;v_state text;
begin
 if coalesce(p_event,'') !~ '^evt_[a-zA-Z0-9_]+ is null or p_outcome not in ('expired_unpaid_session','ended_subscription')
 then raise exception 'paid_launch_terminal_invalid';end if;
 select * into claim from private.paid_launch_reservations where id=p_id for update;
 if not found then raise exception 'paid_launch_not_found';end if;
 v_state=case p_outcome when 'expired_unpaid_session' then 'released' else 'ended' end;
 if claim.state=v_state and claim.terminal_event=p_event and
   (case v_state when 'released' then claim.provider_session else claim.provider_subscription end)=p_provider_ref
 then return claim;end if;
 if not ((claim.state='bound' and v_state='released' and claim.provider_session=p_provider_ref)
      or (claim.state='paid' and v_state='ended' and claim.provider_subscription=p_provider_ref))
 then raise exception 'paid_launch_invalid_terminal_state';end if;
 update private.paid_launch_reservations set state=v_state,terminal_event=p_event where id=p_id returning * into claim;
 return claim;
end$$;

-- Server-only renewal contract. No autocharge, no payment record, no grant.
-- Binding survives regular price edits; cancellation ends the lock permanently.
create function private.paid_launch_renewal_matches(p_subscription text,p_customer text,p_price text,p_amount bigint,p_currency text)
returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from private.paid_launch_reservations r
   where r.state='paid' and r.provider_subscription=p_subscription and r.provider_customer=p_customer
    and r.provider_price=p_price and r.launch_amount=p_amount and p_currency='mxn');
$$;
revoke all on function private.paid_launch_reserve(uuid,uuid),
 private.paid_launch_bind(uuid,text,text,text),private.paid_launch_confirm(uuid,text,text,text,text,text,text,bigint,text),
 private.paid_launch_terminal(uuid,text,text,text),private.paid_launch_renewal_matches(text,text,text,bigint,text)
 from public,anon,authenticated,service_role;
commit; or p_provider_ref is null
 or p_outcome is null or p_outcome not in ('expired_unpaid_session','ended_subscription')
 then raise exception 'paid_launch_terminal_invalid';end if;
 select * into claim from private.paid_launch_reservations where id=p_id for update;
 if not found then raise exception 'paid_launch_not_found';end if;
 v_state=case p_outcome when 'expired_unpaid_session' then 'released' else 'ended' end;
 if claim.state=v_state and claim.terminal_event=p_event and
   (case v_state when 'released' then claim.provider_session else claim.provider_subscription end)=p_provider_ref
 then return claim;end if;
 if not ((claim.state='bound' and v_state='released' and claim.provider_session=p_provider_ref)
      or (claim.state='paid' and v_state='ended' and claim.provider_subscription=p_provider_ref))
 then raise exception 'paid_launch_invalid_terminal_state';end if;
 update private.paid_launch_reservations set state=v_state,terminal_event=p_event where id=p_id returning * into claim;
 return claim;
end$$;

-- Server-only renewal contract. No autocharge, no payment record, no grant.
-- Binding survives regular price edits; cancellation ends the lock permanently.
create function private.paid_launch_renewal_matches(p_subscription text,p_customer text,p_price text,p_amount bigint,p_currency text)
returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from private.paid_launch_reservations r
   where r.state='paid' and r.provider_subscription=p_subscription and r.provider_customer=p_customer
    and r.provider_price=p_price and r.launch_amount=p_amount and p_currency='mxn');
$$;
revoke all on function private.paid_launch_reserve(uuid,uuid),
 private.paid_launch_bind(uuid,text,text,text),private.paid_launch_confirm(uuid,text,text,text,text,text,text,bigint,text),
 private.paid_launch_terminal(uuid,text,text,text),private.paid_launch_renewal_matches(text,text,text,bigint,text)
 from public,anon,authenticated,service_role;
commit;