-- Durable single-use nonces for server-issued operational confirmations.
-- Proposed; apply after the payment and inventory modules. The gateway uses it
-- only when OPERATIONAL_CONFIRMATION_STORE=database; the sandbox default stays
-- in memory. Consume is one atomic UPDATE, so two gateway instances cannot both
-- redeem the same nonce.
begin;

create table if not exists private.vet_operational_confirmations (
  nonce text primary key check (nonce ~ '^[a-f0-9]{48}$'),
  actor_id uuid not null references auth.users(id),
  clinic_id uuid not null references public.clinics(id),
  operation_id text not null check (operation_id ~ '^[a-f0-9]{48}$'),
  tool text not null check (tool = 'payment.reference.prefill'),
  fingerprint text not null check (fingerprint ~ '^[a-f0-9]{16}$'),
  payload_hash text not null check (payload_hash ~ '^[a-f0-9]{64}$'),
  issued_at timestamptz not null,
  expires_at timestamptz not null,
  used_at timestamptz,
  used_by uuid references auth.users(id),
  created_at timestamptz not null default clock_timestamp(),
  check (expires_at > issued_at),
  check (expires_at <= issued_at + interval '10 minutes')
);
create index if not exists vet_operational_confirmations_expiry
  on private.vet_operational_confirmations (expires_at);
revoke all on private.vet_operational_confirmations from public, anon, authenticated;

create or replace function public.operational_confirmation_issue(
  p_nonce text,
  p_clinic uuid,
  p_operation text,
  p_tool text,
  p_fingerprint text,
  p_payload_hash text,
  p_issued_at timestamptz,
  p_expires_at timestamptz
) returns void language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null
    or p_nonce is null or p_nonce !~ '^[a-f0-9]{48}$'
    or p_clinic is null
    or p_operation is null or p_operation !~ '^[a-f0-9]{48}$'
    or p_tool is distinct from 'payment.reference.prefill'
    or p_fingerprint is null or p_fingerprint !~ '^[a-f0-9]{16}$'
    or p_payload_hash is null or p_payload_hash !~ '^[a-f0-9]{64}$'
    or p_issued_at is null or p_expires_at is null
    or p_expires_at <= p_issued_at
    or p_expires_at > p_issued_at + interval '10 minutes'
    or p_issued_at < clock_timestamp() - interval '2 minutes'
    or p_issued_at > clock_timestamp() + interval '2 minutes'
    or not private.inv_access(p_clinic)
  then raise exception 'confirmation_issue_denied'; end if;
  insert into private.vet_operational_confirmations
    (nonce, actor_id, clinic_id, operation_id, tool, fingerprint, payload_hash, issued_at, expires_at)
  values
    (p_nonce, auth.uid(), p_clinic, p_operation, p_tool, p_fingerprint, p_payload_hash, p_issued_at, p_expires_at);
exception
  when unique_violation then raise exception 'confirmation_nonce_conflict';
end$$;

create or replace function public.operational_confirmation_consume(
  p_nonce text,
  p_clinic uuid,
  p_operation text,
  p_tool text,
  p_fingerprint text,
  p_payload_hash text
) returns void language plpgsql security definer set search_path='' as $$
declare v_nonce text; v_used timestamptz; v_expires timestamptz;
begin
  if auth.uid() is null
    or p_nonce is null or p_nonce !~ '^[a-f0-9]{48}$'
    or p_clinic is null
    or p_operation is null or p_operation !~ '^[a-f0-9]{48}$'
    or p_tool is distinct from 'payment.reference.prefill'
    or p_fingerprint is null or p_fingerprint !~ '^[a-f0-9]{16}$'
    or p_payload_hash is null or p_payload_hash !~ '^[a-f0-9]{64}$'
    or not private.inv_access(p_clinic)
  then raise exception 'confirmation_consume_denied'; end if;

  update private.vet_operational_confirmations
     set used_at = clock_timestamp(), used_by = auth.uid()
   where nonce = p_nonce
     and used_at is null
     and expires_at > clock_timestamp()
     and actor_id = auth.uid()
     and clinic_id = p_clinic
     and operation_id = p_operation
     and tool = p_tool
     and fingerprint = p_fingerprint
     and payload_hash = p_payload_hash
  returning nonce into v_nonce;
  if v_nonce is not null then return; end if;

  select used_at, expires_at into v_used, v_expires
    from private.vet_operational_confirmations where nonce = p_nonce;
  if not found then raise exception 'confirmation_unknown'; end if;
  if v_used is not null then raise exception 'confirmation_already_used'; end if;
  if v_expires <= clock_timestamp() then raise exception 'confirmation_expired'; end if;
  raise exception 'confirmation_payload_mismatch';
end$$;

revoke all on function public.operational_confirmation_issue(text,uuid,text,text,text,text,timestamptz,timestamptz) from public, anon;
revoke all on function public.operational_confirmation_consume(text,uuid,text,text,text,text) from public, anon;
grant execute on function public.operational_confirmation_issue(text,uuid,text,text,text,text,timestamptz,timestamptz) to authenticated;
grant execute on function public.operational_confirmation_consume(text,uuid,text,text,text,text) to authenticated;

-- Expired rows are pruned by a scheduled job owned by the database operator
-- (for example, a daily delete where expires_at < now() - interval '1 day');
-- the expiry index keeps that scan cheap.
commit;
