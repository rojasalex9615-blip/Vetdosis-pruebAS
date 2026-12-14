-- Candidate only. After 13I2/14F. No seed, no provider call, no posted sale.
-- One designated synthetic service per clinic; enable only in isolated QA.
begin;

create table private.cash_pending_qa_scope (
  clinic_id uuid primary key references public.clinics(id),
  service_id uuid not null
);
create table private.cash_pending_qa_intents (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id),
  shift_id uuid not null references public.inventory_cash_shifts(id),
  actor_id uuid not null references auth.users(id),
  service_id uuid not null,
  service_version integer not null,
  amount numeric(18,2) not null check (amount > 0),
  operation_id text not null check (operation_id ~ '^[a-f0-9]{48}$'),
  created_at timestamptz not null,
  expires_at timestamptz not null check (expires_at > created_at),
  unique (shift_id, operation_id)
);
create index cash_pending_qa_by_shift_expiry
  on private.cash_pending_qa_intents (shift_id, expires_at desc);

alter table private.cash_pending_qa_scope enable row level security;
alter table private.cash_pending_qa_intents enable row level security;
revoke all on private.cash_pending_qa_scope, private.cash_pending_qa_intents
  from public, anon, authenticated;

-- With only p_shift, resume the current pending intent. With all create args,
-- reserve the exact current catalog price for one synthetic service.
create function public.inv_cash_pending_qa(
  p_shift uuid,
  p_service uuid default null,
  p_version integer default null,
  p_expected_total text default null,
  p_operation text default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  sh public.inventory_cash_shifts;
  s public.clinic_services;
  attempt private.cash_pending_qa_intents;
  allowed_service uuid;
  actor uuid := auth.uid();
  at_time timestamptz;
begin
  if actor is null then raise exception 'authentication_required'; end if;
  if p_operation is not null then
    perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(actor::text,9061));
  end if;
  -- Serialize intent creation per shift and coordinate with shift closure.
  select * into sh from public.inventory_cash_shifts where id = p_shift for update;
  if not found or sh.cashier_id is distinct from actor then
    raise exception 'own_shift_required';
  end if;
  if sh.closed_at is not null then raise exception 'closed_shift'; end if;
  if not coalesce(private.inv_access(sh.clinic_id), false)
     or not coalesce(private.inventory_current(sh.clinic_id,'sales.collect'), false)
     or not coalesce(private.inventory_current(sh.clinic_id,'sales.manual'), false) then
    raise exception 'explicit_permission_required';
  end if;
  select q.service_id into allowed_service from private.cash_pending_qa_scope q
    where q.clinic_id = sh.clinic_id;
  if not found then return jsonb_build_object('enabled',false); end if;
  perform public.beta_access_check(p_operation is not null, sh.clinic_id);
  at_time := clock_timestamp();

  if p_service is null and p_version is null and p_expected_total is null and p_operation is null then
    select * into attempt from private.cash_pending_qa_intents i
      where i.shift_id = sh.id and i.actor_id = actor and i.service_id = allowed_service
        and i.expires_at > at_time order by i.expires_at desc limit 1;
    if not found then return jsonb_build_object('enabled',true,'service_id',allowed_service); end if;
  else
    if p_service is distinct from allowed_service or p_version is null
       or p_operation is null or p_operation !~ '^[a-f0-9]{48}$'
       or p_expected_total is null or p_expected_total !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' then
      raise exception 'cash_pending_qa_invalid';
    end if;
    select * into attempt from private.cash_pending_qa_intents i
      where i.shift_id = sh.id and i.operation_id = p_operation;
    if found then
      if attempt.actor_id is distinct from actor or attempt.service_id <> p_service
         or attempt.service_version <> p_version or attempt.amount <> p_expected_total::numeric then
        raise exception 'operation_content_changed';
      end if;
    else
      select * into s from public.clinic_services
        where id = p_service and clinic_id = sh.clinic_id and active;
      if not found or s.version is distinct from p_version then raise exception 'service_version_changed'; end if;
      if s.price is null or s.price <= 0 or s.price <> p_expected_total::numeric then
        raise exception 'sale_total_changed';
      end if;
      select * into attempt from private.cash_pending_qa_intents i
        where i.shift_id = sh.id and i.expires_at > at_time
        order by i.expires_at desc limit 1;
      if found then
        raise exception 'cash_pending_qa_already_open';
      else
        insert into private.cash_pending_qa_intents
          (clinic_id,shift_id,actor_id,service_id,service_version,amount,operation_id,created_at,expires_at)
        values (sh.clinic_id,sh.id,actor,p_service,p_version,s.price,p_operation,at_time,at_time+interval '10 minutes')
        returning * into attempt;
      end if;
    end if;
  end if;

  return jsonb_build_object('enabled',true,'service_id',allowed_service,
    'id',attempt.id,'total',attempt.amount::text,'currency','MXN','expires_at',attempt.expires_at,
    'state',case when attempt.expires_at > at_time then 'pending' else 'expired' end);
end;
$$;

revoke all on function public.inv_cash_pending_qa(uuid,uuid,integer,text,text) from public,anon,authenticated;
grant execute on function public.inv_cash_pending_qa(uuid,uuid,integer,text,text) to authenticated;
commit;
