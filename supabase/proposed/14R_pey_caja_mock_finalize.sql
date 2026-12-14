-- Simulated checkout only. Apply in a disposable database after 14Q.
-- No external webhook, grant, clinic seed, payable QR, or real ledger writes.
begin;
create table private.pey_qa_stock (
  clinic_id uuid primary key references private.cash_pending_qa_scope(clinic_id),
  sku text not null check (sku like 'QA-%'),
  units integer not null check (units >= 0)
);
create table private.pey_qa_qr (
  intent_id uuid primary key references private.cash_pending_qa_intents(id),
  qr_id text not null unique check (qr_id like 'qr_qa_%'),
  num_ref text not null unique check (num_ref ~ '^[0-9]{1,7}$')
);
create table private.pey_qa_receipts (
  transaction_id text primary key check (transaction_id ~ '^[0-7][0-9A-HJKMNP-TV-Z]{25}$'),
  intent_id uuid not null references private.pey_qa_qr(intent_id),
  amount_cents bigint not null check (amount_cents > 0),
  verdict text not null
    check (verdict in ('wrong_amount','expired','shift_closed','already_paid','out_of_stock','paid'))
);
create table private.pey_qa_sales (
  intent_id uuid primary key references private.pey_qa_qr(intent_id),
  transaction_id text not null unique references private.pey_qa_receipts(transaction_id),
  sku text not null check (sku like 'QA-%'),
  quantity integer not null check (quantity = 1),
  amount_cents bigint not null check (amount_cents > 0)
);

alter table private.pey_qa_stock enable row level security;
alter table private.pey_qa_qr enable row level security;
alter table private.pey_qa_receipts enable row level security;
alter table private.pey_qa_sales enable row level security;
revoke all on private.pey_qa_stock, private.pey_qa_qr, private.pey_qa_receipts, private.pey_qa_sales
  from public,anon,authenticated;

create function private.pey_qa_finalize(
  p_qr text, p_tx text, p_key text, p_account text, p_ref text,
  p_cents bigint, p_paid_at bigint
) returns text language plpgsql security invoker set search_path = '' as $$
declare
  q private.pey_qa_qr;
  i private.cash_pending_qa_intents;
  sh public.inventory_cash_shifts;
  taken_sku text;
  outcome text;
begin
  -- Synthetic IDs only; this function cannot accept real provider events.
  if p_key is distinct from '00000000000000000000000002'
     or p_account is distinct from '00000000000000000000000001'
     or p_cents is null or p_cents <= 0 or p_paid_at is null then
    raise exception 'pey_qa_invalid_confirmation';
  end if;
  select * into q from private.pey_qa_qr where qr_id=p_qr and num_ref=p_ref;
  if not found then return 'unknown_qr'; end if;
  select * into strict i from private.cash_pending_qa_intents where id=q.intent_id;
  -- Same lock order as the quote RPC: shift first, then any SKU allocation.
  select * into strict sh from public.inventory_cash_shifts where id=i.shift_id for update;
  if not exists(select 1 from private.cash_pending_qa_scope s
     where s.clinic_id=i.clinic_id and s.service_id=i.service_id) then
    raise exception 'pey_qa_disabled';
  end if;
  insert into private.pey_qa_receipts values (p_tx,i.id,p_cents,'wrong_amount')
    on conflict (transaction_id) do nothing;
  if not found then return 'duplicate'; end if;

  if p_cents <> i.amount * 100 then outcome := 'wrong_amount';
  elsif p_paid_at < floor(extract(epoch from i.created_at))
     or p_paid_at >= ceil(extract(epoch from i.expires_at)) then outcome := 'expired';
  elsif exists(select 1 from private.pey_qa_sales where intent_id=i.id) then outcome := 'already_paid';
  elsif sh.closed_at is not null then outcome := 'shift_closed';
  else
    update private.pey_qa_stock set units=units-1
      where clinic_id=i.clinic_id and units>0 returning sku into taken_sku;
    if not found then outcome := 'out_of_stock';
    else
      insert into private.pey_qa_sales values (i.id,p_tx,taken_sku,1,p_cents);
      outcome := 'paid';
    end if;
  end if;
  update private.pey_qa_receipts set verdict=outcome where transaction_id=p_tx;
  return outcome;
end;
$$;
revoke all on function private.pey_qa_finalize(text,text,text,text,text,bigint,bigint)
  from public,anon,authenticated;
commit;
