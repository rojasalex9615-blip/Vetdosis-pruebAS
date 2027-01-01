-- Apply with the matching app and forms-pdf after 13J4.
-- The original PDF stays byte-for-byte identical to the file reviewed.
begin;
create table private.form_issue_signatures (
  document_id uuid primary key references public.form_documents(id),
  event_id uuid not null unique references private.form_flow_events(id),
  issuer_name text not null,
  issuer_license text,
  signature jsonb not null
);
alter table private.form_issue_signatures enable row level security;
revoke all on private.form_issue_signatures from public,anon,authenticated,service_role;
create trigger immutable before update or delete on private.form_issue_signatures
 for each row execute function private.permission_immutable();

create function public.form_issue_signed(p_id uuid,p_revision integer,p_pdf_hash text,p_signature jsonb,p_confirmed boolean)
returns void language plpgsql security definer set search_path='' as $$
declare d public.form_documents; event uuid; issuer jsonb; profile jsonb;
begin
  d=private.form_flow_lock(p_id);
  if p_confirmed is distinct from true then raise exception 'explicit_issuance_required'; end if;
  perform private.form_validate_signature(p_signature);
  -- Keep all of 13J4's authorization, version, content and artifact checks.
  perform public.form_document_finalize(p_id,p_revision,p_pdf_hash);
  select id into strict event from private.form_flow_events
   where document_id=p_id and revision=p_revision and kind='issuance'
     and actor_id=auth.uid() and payload->>'pdf_hash'=p_pdf_hash;
  if d.state='signed' then
    if not exists(select 1 from private.form_issue_signatures where event_id=event and signature=p_signature)
      then raise exception 'signed_document_is_immutable'; end if;
    return;
  end if;
  select person into strict issuer from jsonb_array_elements(jsonb_build_array(
    d.snapshot#>'{form_identity,responsible}',d.snapshot#>'{form_identity,author}',d.snapshot#>'{form_identity,attention}'
  )) with ordinality x(person,n) where person->>'user_id'=auth.uid()::text order by n limit 1;
  -- Never attribute the responsible doctor's license to a different issuer.
  if d.responsible_id<>auth.uid() and private.clinical_professional_at(d.clinic_id,auth.uid(),clock_timestamp()) then
    select private.rx_profile(id) into profile from public.professional_profiles
     where clinic_id=d.clinic_id and user_id=auth.uid();
    if nullif(profile->>'license','') is not null and nullif(profile->>'name','') is not null then
      issuer=profile;
    end if;
  end if;
  insert into private.form_issue_signatures values(p_id,event,issuer->>'name',issuer->>'license',p_signature);
end $$;

create function public.form_issue_receipt(p_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare d public.form_documents; receipt private.form_issue_signatures; responsible jsonb; e private.form_flow_events;
begin
  select * into d from public.form_documents where id=p_id;
  if not found or d.state<>'signed' then
    raise exception 'document_access_denied';
  end if;
  select ev.* into e from private.form_issue_signatures s join private.form_flow_events ev on ev.id=s.event_id
   where s.document_id=d.id and ev.document_id=d.id and ev.kind='issuance'
     and ev.revision=d.revision and ev.payload->>'pdf_hash'=d.pdf_hash;
  if not found then return null; end if;
  select * into strict receipt from private.form_issue_signatures where event_id=e.id;
  responsible=d.snapshot#>'{form_identity,responsible}';
  return jsonb_build_object('document_id',d.id,'pdf_hash',d.pdf_hash,'revision',d.revision,
    'issued_at',d.accepted_at,'event_id',e.id,'clinic_name',d.snapshot->>'clinic_name',
    'branding',d.branding,'title',d.snapshot#>>'{schema,title}','patient',d.snapshot#>>'{patient,name}',
    'issuer',receipt.issuer_name,'issuer_license',receipt.issuer_license,'signature',receipt.signature,
    'responsible',responsible->>'name','license',responsible->>'license');
end $$;
revoke execute on function public.form_document_finalize(uuid,integer,text) from public,anon,authenticated;
revoke all on function public.form_issue_signed(uuid,integer,text,jsonb,boolean),public.form_issue_receipt(uuid) from public,anon,service_role;
grant execute on function public.form_issue_signed(uuid,integer,text,jsonb,boolean) to authenticated;
-- Only the PDF function can see raw strokes. It checks the original document
-- through the caller's authenticated connection before and after rendering.
revoke all on function public.form_issue_receipt(uuid) from authenticated;
grant execute on function public.form_issue_receipt(uuid) to service_role;
commit;
