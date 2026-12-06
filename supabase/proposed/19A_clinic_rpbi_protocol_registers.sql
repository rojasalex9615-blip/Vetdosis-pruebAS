-- Candidate. Requires 11A permissions and patient operation receipts.
begin;
do $$
begin
  if (select enforcement_enabled from private.permission_policy)
     or (select admissions_enabled or enforcement_enabled from private.beta_policy) then
    raise exception 'closed_beta_and_dormant_permissions_required';
  end if;
end
$$;

insert into private.permission_catalog(code,label,procedure_scoped,requires_professional) values
  ('rpbi.read','Consultar bitácora RPBI',false,false),
  ('rpbi.record','Registrar movimientos RPBI',false,false),
  ('protocol.read','Consultar protocolos de la clínica',false,false),
  ('protocol.manage','Crear versiones de protocolos',false,false),
  ('protocol.approve','Revisar y aprobar una versión de protocolo',false,true)
on conflict(code) do nothing;

create table private.clinic_register_events (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id),
  kind text not null check(kind in ('rpbi','protocol')),
  data jsonb not null check(jsonb_typeof(data)='object'),
  previous_id uuid unique references private.clinic_register_events(id),
  actor_id uuid not null references auth.users(id),
  grant_id uuid not null references private.member_permission_grants(id),
  recorded_at timestamptz not null default clock_timestamp()
);
create index on private.clinic_register_events(clinic_id,kind,recorded_at desc,id desc);
alter table private.clinic_register_events enable row level security;
revoke all on private.clinic_register_events from public,anon,authenticated,service_role;
create trigger immutable before update or delete on private.clinic_register_events
for each row execute function private.permission_immutable();

create function private.clinic_register_grant(p_clinic uuid,p_code text)
returns uuid language plpgsql security definer set search_path='' as $$
declare granted uuid;
begin
  granted=private.permission_require(p_clinic,p_code);
  if not exists(select 1 from private.member_permission_grants g
      where g.id=granted and g.valid_until>clock_timestamp()) then
    raise exception 'explicit_permission_required';
  end if;
  return granted;
end
$$;
revoke all on function private.clinic_register_grant(uuid,text)
from public,anon,authenticated,service_role;

create function public.clinic_register_list(
  p_clinic uuid,p_kind text,p_offset integer default 0
) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare items jsonb; more boolean; writable boolean; approvable boolean;
begin
  if p_kind not in ('rpbi','protocol') or p_kind is null
      or p_offset is null or p_offset<0 then
    raise exception 'invalid_register_page';
  end if;
  perform private.clinic_register_grant(p_clinic,p_kind||'.read');
  select coalesce(jsonb_agg(to_jsonb(row) order by row.recorded_at desc,row.id desc),'[]')
  into items from (
    select e.*,exists(select 1 from private.clinic_register_events child
      where child.previous_id=e.id) as superseded
    from private.clinic_register_events e
    where e.clinic_id=p_clinic and e.kind=p_kind
    order by e.recorded_at desc,e.id desc limit 50 offset p_offset
  ) row;
  select exists(select 1 from private.clinic_register_events e
    where e.clinic_id=p_clinic and e.kind=p_kind
    limit 1 offset (p_offset+50)) into more;
  select exists(select 1 from private.member_permission_grants g
    where g.id=private.permission_effective(p_clinic,auth.uid(),
      case p_kind when 'rpbi' then 'rpbi.record' else 'protocol.manage' end)
      and g.valid_until>clock_timestamp()) into writable;
  select exists(select 1 from private.member_permission_grants g
    where g.id=private.permission_effective(p_clinic,auth.uid(),'protocol.approve')
      and g.valid_until>clock_timestamp()) into approvable;
  return jsonb_build_object('schema_version',1,'clinic_id',p_clinic,'kind',p_kind,
    'records',items,'has_more',more,'can_write',writable,'can_approve',approvable);
end
$$;

create function public.clinic_register_append(
  p_clinic uuid,p_kind text,p_data jsonb,p_previous uuid,p_operation text
) returns uuid language plpgsql security definer set search_path='' as $$
declare granted uuid; result uuid; fingerprint jsonb; prior private.clinic_register_events;
  key text; status text;
begin
  if p_kind is null or p_kind not in ('rpbi','protocol') then
    raise exception 'invalid_register_kind';
  end if;
  -- Serialize writers, including permission changes and retries.
  perform 1 from public.clinics where id=p_clinic for update;
  perform private.clinic_register_grant(p_clinic,p_kind||'.read');
  granted=private.clinic_register_grant(p_clinic,
    case p_kind when 'rpbi' then 'rpbi.record' else 'protocol.manage' end);
  if jsonb_typeof(p_data) is distinct from 'object'
      or octet_length(p_data::text)>40000 then
    raise exception 'invalid_register_data';
  end if;
  for key in select jsonb_object_keys(p_data) loop
    if jsonb_typeof(p_data->key) is distinct from 'string'
        or length(p_data->>key)>10000 then
      raise exception 'invalid_register_field';
    end if;
    if (p_kind='rpbi' and key not in ('title','stage','waste_type','quantity_status',
        'quantity','unit','observed_at','area','provider','proof_reference','notes','reason'))
      or (p_kind='protocol' and key not in ('title','document_reference','version',
        'applicability','steps','status','reviewed','reason')) then
      raise exception 'invalid_register_field';
    end if;
  end loop;
  if nullif(btrim(p_data->>'title'),'') is null then
    raise exception 'register_title_required';
  end if;
  if p_previous is not null then
    select * into prior from private.clinic_register_events
    where id=p_previous and clinic_id=p_clinic and kind=p_kind for update;
    if not found then raise exception 'previous_register_not_found'; end if;
    if nullif(btrim(p_data->>'reason'),'') is null then
      raise exception 'register_reason_required';
    end if;
  end if;
  if p_kind='rpbi' then
    if coalesce(p_data->>'stage','') not in ('generation','storage','collection','incident')
        or nullif(btrim(p_data->>'waste_type'),'') is null
        or nullif(btrim(p_data->>'area'),'') is null
        or coalesce(p_data->>'quantity_status','') not in ('measured','estimated','unknown') then
      raise exception 'invalid_rpbi_fields';
    end if;
    if p_data->>'stage' in ('storage','collection') and p_previous is null then
      raise exception 'previous_register_required';
    end if;
    if nullif(btrim(p_data->>'observed_at'),'') is null then
      raise exception 'invalid_rpbi_time';
    end if;
    if private.clinical_time(p_data->>'observed_at')>clock_timestamp() then
      raise exception 'invalid_rpbi_time';
    end if;
    if p_data->>'quantity_status'='unknown' then
      if p_data ? 'quantity' or p_data ? 'unit' then
        raise exception 'unknown_quantity_has_value';
      end if;
    elsif coalesce(p_data->>'quantity','') !~ '^\d{1,12}(\.\d{1,6})?$'
        or nullif(btrim(p_data->>'unit'),'') is null then
      raise exception 'exact_rpbi_quantity_required';
    end if;
    if p_data->>'stage'='collection' and
        (nullif(btrim(p_data->>'provider'),'') is null
          or nullif(btrim(p_data->>'proof_reference'),'') is null) then
      raise exception 'collection_evidence_required';
    end if;
  else
    status=p_data->>'status';
    if coalesce(status,'') not in ('draft','approved','retired')
        or nullif(btrim(p_data->>'document_reference'),'') is null
        or nullif(btrim(p_data->>'version'),'') is null
        or nullif(btrim(p_data->>'applicability'),'') is null
        or nullif(btrim(p_data->>'steps'),'') is null then
      raise exception 'invalid_protocol_fields';
    end if;
    if status='approved' then
      granted=private.clinic_register_grant(p_clinic,'protocol.approve');
      if p_data->>'reviewed' is distinct from 'true' or p_previous is null
          or prior.data->>'status'<>'draft'
          or (p_data-'status'-'reviewed'-'reason') is distinct from
             (prior.data-'status'-'reviewed'-'reason') then
        raise exception 'exact_protocol_review_required';
      end if;
    elsif status='retired' and p_previous is null then
      raise exception 'previous_register_required';
    end if;
  end if;
  fingerprint=jsonb_build_object('kind','clinic_register','register',p_kind,
    'previous',p_previous,'data',p_data);
  result=private.vet_receipt(p_clinic,p_operation,fingerprint);
  if result is not null then return result; end if;
  if p_previous is not null and exists(
      select 1 from private.clinic_register_events where previous_id=p_previous) then
    raise exception 'register_revision_conflict';
  end if;
  insert into private.clinic_register_events(clinic_id,kind,data,previous_id,actor_id,grant_id)
  values(p_clinic,p_kind,p_data,p_previous,auth.uid(),granted) returning id into result;
  insert into private.vet_operation_receipts
  values(auth.uid(),p_clinic,p_operation,fingerprint,result);
  perform private.permission_event(p_clinic,'clinic_register_added',result,
    jsonb_build_object('kind',p_kind,'previous_id',p_previous,'grant_id',granted));
  return result;
end
$$;
revoke all on function public.clinic_register_list(uuid,text,integer),
  public.clinic_register_append(uuid,text,jsonb,uuid,text) from public,anon,service_role;
grant execute on function public.clinic_register_list(uuid,text,integer),
  public.clinic_register_append(uuid,text,jsonb,uuid,text) to authenticated;
select private.beta_install_guards();
notify pgrst,'reload schema';
commit;
