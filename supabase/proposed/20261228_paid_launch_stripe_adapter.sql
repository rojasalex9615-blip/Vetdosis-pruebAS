-- Candidate only: never install with production or remote migrations.
-- Requires #303 and #313. Keep both policies disabled; no runtime execute grants.
begin;
alter table private.paid_launch_reservations
 add column provider_account text,
 add column provider_livemode boolean,
 add constraint paid_launch_stripe_account_check check(provider_account is null or provider_account ~ '^acct_[A-Za-z0-9]+$'),
 add constraint paid_launch_test_only check(provider_livemode is null or provider_livemode=false),
 add constraint paid_launch_account_mode_pair check((provider_account is null)=(provider_livemode is null));
create table private.paid_launch_stripe_policy(
 singleton boolean primary key default true check(singleton),
 enabled boolean not null default false,
 stripe_account text check(stripe_account is null or stripe_account ~ '^acct_[A-Za-z0-9]+$'),
 check(not enabled or stripe_account is not null)
);
insert into private.paid_launch_stripe_policy(singleton) values (true);
alter table private.paid_launch_stripe_policy enable row level security;
revoke all on private.paid_launch_stripe_policy from public,anon,authenticated,service_role;
-- A second ledger stores the exact Stripe charge / intent binding; both must
-- be unique across invoices. Payment/grant/slot/receipt are a single transaction.
create table private.paid_launch_stripe_receipts(
 invoice_id text primary key references public.subscription_payments(invoice_id),
 reservation_id uuid not null references private.paid_launch_reservations(id),
 charge_id text not null unique check(charge_id ~ '^ch_[A-Za-z0-9_]+$'),
 intent_id text not null unique check(intent_id ~ '^pi_[A-Za-z0-9_]+$'),
 reason text not null check(reason in ('subscription_create','subscription_cycle')),
 grant_id uuid not null unique references public.subscription_grants(id),
 created_at timestamptz not null default clock_timestamp()
);
alter table private.paid_launch_stripe_receipts enable row level security;
revoke all on private.paid_launch_stripe_receipts from public,anon,authenticated,service_role;

create function private.paid_launch_stripe_guard(p_account text,p_live boolean)
returns void language plpgsql set search_path='' as $$
begin
 if p_live is distinct from false or not exists(
  select 1 from private.paid_launch_stripe_policy where singleton and enabled and stripe_account=p_account
 ) then raise exception 'paid_launch_stripe_disabled_or_wrong_account';end if;
end$$;
-- All public RPC candidates are invoker (no escalation), revoked even from the
-- service role. They are exercised as owner in synthetic CI only. A later
-- deployment review must provide dedicated trusted access; no runtime route now.
create function public.paid_launch_stripe_reserve(p_request uuid,p_actor uuid,p_account text,p_live boolean)
returns jsonb language plpgsql set search_path='' as $$
declare c private.paid_launch_reservations;
begin
 perform private.paid_launch_stripe_guard(p_account,p_live);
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

create function public.paid_launch_stripe_find(p_ref text,p_account text,p_live boolean)
returns jsonb language plpgsql set search_path='' as $$
declare c private.paid_launch_reservations;
begin
 perform private.paid_launch_stripe_guard(p_account,p_live);
 select * into c from private.paid_launch_reservations
  where provider_account=p_account and provider_livemode=false
  and (provider_session=p_ref or provider_subscription=p_ref);
 if not found then return null;end if;
 return to_jsonb(c);
end$$;

create function public.paid_launch_stripe_bind(p_id uuid,p_account text,p_live boolean,p_session text,p_customer text,p_price text)
returns jsonb language plpgsql set search_path='' as $$
declare c private.paid_launch_reservations;
begin
 perform private.paid_launch_stripe_guard(p_account,p_live);
 if coalesce(p_session,'') !~ '^cs_test_[A-Za-z0-9_]+$'
   then raise exception 'paid_launch_test_session_required';end if;
 select * into c from private.paid_launch_reservations where id=p_id for update;
 if not found or c.provider_account is distinct from p_account or c.provider_livemode is distinct from false
 then raise exception 'paid_launch_wrong_account_binding';end if;
 c:=private.paid_launch_bind(p_id,p_session,p_customer,p_price);
 return to_jsonb(c);
end$$;

create function public.paid_launch_stripe_has_invoice(p_invoice text,p_reservation uuid,p_account text,p_live boolean)
returns boolean language plpgsql set search_path='' as $$
begin
 perform private.paid_launch_stripe_guard(p_account,p_live);
 return exists(select 1 from private.paid_launch_stripe_receipts p join private.paid_launch_reservations r
  on r.id=p.reservation_id where p.invoice_id=p_invoice and p.reservation_id=p_reservation
  and r.provider_account=p_account and r.provider_livemode=false);
end$$;

create function public.paid_launch_stripe_invoice(
 p_id uuid,p_account text,p_live boolean,p_session text,p_customer text,p_price text,p_subscription text,
 p_invoice text,p_event text,p_amount bigint,p_currency text,p_start timestamptz,p_end timestamptz,
 p_reason text,p_intent text,p_charge text)
returns uuid language plpgsql set search_path='' as $$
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
 if p_end<=clock_timestamp() or p_start>clock_timestamp()+interval '10 minutes'
 then raise exception 'paid_launch_invoice_period_not_current';end if;
 if c.state='bound' then
  if p_reason<>'subscription_create' or exists(select 1 from public.subscription_payments where clinic_id=c.clinic_id)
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

create function public.paid_launch_stripe_terminal(
 p_id uuid,p_account text,p_live boolean,p_ref text,p_event text,p_outcome text)
returns jsonb language plpgsql set search_path='' as $$
declare c private.paid_launch_reservations;
begin
 perform private.paid_launch_stripe_guard(p_account,p_live);
 select * into c from private.paid_launch_reservations where id=p_id for update;
 if not found or c.provider_account is distinct from p_account or c.provider_livemode is distinct from false
 then raise exception 'paid_launch_wrong_account_binding';end if;
 -- The canonical provider checks are performed in the signed adapter. This
 -- SQL boundary authorizes neither browser return nor local expiry.
 if p_outcome='expired_unpaid_session' then
   if c.state='released' and c.provider_session=p_ref then return to_jsonb(c);end if;
   if c.state<>'bound' or c.provider_session is distinct from p_ref or exists(
     select 1 from public.subscription_payments where request_id=c.request_id
   ) then raise exception 'paid_launch_expiry_conflict';end if;
 elsif p_outcome='ended_subscription' then
   if c.state='ended' and c.provider_subscription=p_ref then return to_jsonb(c);end if;
   if c.state<>'paid' or c.provider_subscription is distinct from p_ref
   then raise exception 'paid_launch_termination_conflict';end if;
 else raise exception 'paid_launch_terminal_invalid';end if;
 c:=private.paid_launch_terminal(p_id,p_ref,p_event,p_outcome);
 if p_outcome='ended_subscription' then
  -- Only terminal cancellation, never cancel_at_period_end request/past_due.
  -- Revocation is append-only and preserves all historical data.
  insert into public.subscription_revocations(grant_id,reason)
   select g.id,'Stripe subscription confirmed ended'
   from private.paid_launch_stripe_receipts x join public.subscription_grants g on g.id=x.grant_id
   where x.reservation_id=c.id and g.ends_at>clock_timestamp()
   on conflict(grant_id) do nothing;
 end if;
 return to_jsonb(c);
end$$;

revoke all on function private.paid_launch_stripe_guard(text,boolean),
 public.paid_launch_stripe_reserve(uuid,uuid,text,boolean),
 public.paid_launch_stripe_find(text,text,boolean),
 public.paid_launch_stripe_bind(uuid,text,boolean,text,text,text),
 public.paid_launch_stripe_has_invoice(text,uuid,text,boolean),
 public.paid_launch_stripe_invoice(uuid,text,boolean,text,text,text,text,text,text,bigint,text,timestamptz,timestamptz,text,text,text),
 public.paid_launch_stripe_terminal(uuid,text,boolean,text,text,text)
 from public,anon,authenticated,service_role;
commit;
