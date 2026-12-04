-- Candidate only. Apply after the hospital permission/stay contracts, never directly to production.
-- Longitudinal observations are separate from 14F task care results.
begin;

do $guard$
begin
  if not (select not admissions_enabled and not enforcement_enabled
          from private.beta_policy)
     or (select enforcement_enabled from private.permission_policy) then
    raise exception 'closed_beta_and_dormant_permissions_required';
  end if;
end
$guard$;

create table private.hospital_monitoring_events (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics(id),
  stay_id uuid not null,
  patient_id uuid not null references public.vet_patients(id),
  kind text not null check (kind in ('observation','fluid','device_volumes')),
  code text not null,
  status text check (status in ('measured','estimated','absent')),
  observed_at timestamptz not null,
  value_text text,
  unit text,
  volume_ml numeric(18,6),
  method_code text,
  method_description text,
  device_id text,
  tvi_ml numeric(18,6),
  vtbi_ml numeric(18,6),
  notes text,
  actor_id uuid not null references auth.users(id),
  permission_grant_id uuid not null references private.member_permission_grants(id),
  created_at timestamptz not null default clock_timestamp(),
  replaces_id uuid unique references private.hospital_monitoring_events(id),
  correction_reason text,
  foreign key (clinic_id,stay_id) references public.hospital_stays(clinic_id,id),
  check (value_text is null or length(btrim(value_text)) between 1 and 2000),
  check (unit is null or length(btrim(unit)) between 1 and 40),
  check (method_description is null or length(btrim(method_description)) between 1 and 300),
  check (device_id is null or length(btrim(device_id)) between 1 and 120),
  check (notes is null or length(btrim(notes)) between 1 and 4000),
  check (method_code is null or method_code ~ '^T20-0[1-9]$'),
  check (volume_ml is null or volume_ml >= 0),
  check (tvi_ml is null or tvi_ml >= 0),
  check (vtbi_ml is null or vtbi_ml >= 0),
  check (
    (kind='observation'
      and code ~ '^T19-(0[1-9]|1[0-9]|20)$'
      and status is not null
      and volume_ml is null and tvi_ml is null and vtbi_ml is null
      and ((status='absent' and value_text is null and unit is null)
        or (status<>'absent' and value_text is not null)))
    or
    (kind='fluid'
      and code in ('infusion','medication','flush','enteral','oral','urine',
                   'vomit','diarrhea','drainage','gastricResidual','other')
      and status is not null
      and value_text is null and unit is null
      and tvi_ml is null and vtbi_ml is null
      and ((status='absent' and volume_ml is null)
        or (status<>'absent' and volume_ml is not null)))
    or
    (kind='device_volumes'
      and code='device_volumes'
      and status is null and value_text is null and unit is null
      and volume_ml is null and method_code is null
      and method_description is null
      and device_id is not null
      and (tvi_ml is not null or vtbi_ml is not null))
  ),
  check ((replaces_id is null and correction_reason is null)
      or (replaces_id is not null and correction_reason is not null
          and length(btrim(correction_reason)) between 1 and 1000))
);

create index hospital_monitoring_stay_time
  on private.hospital_monitoring_events(clinic_id,stay_id,observed_at desc,id desc);
alter table private.hospital_monitoring_events enable row level security;
revoke all on private.hospital_monitoring_events from public,anon,authenticated,service_role;
create trigger immutable before update or delete
  on private.hospital_monitoring_events for each row
  execute function private.permission_immutable();

create function public.hospital_monitoring_list(
  p_clinic uuid, p_stay uuid, p_limit integer default 100, p_offset integer default 0
) returns jsonb language plpgsql stable security definer set search_path='' as $fn$
declare s public.hospital_stays; items jsonb; more boolean;
begin
  if p_limit is null or p_limit not between 1 and 200
     or p_offset is null or p_offset not between 0 and 10000 then
    raise exception 'invalid_page';
  end if;
  if not private.hospital_readable(p_clinic)
     or not exists (
       select 1 from private.member_permission_grants g
       where g.id=private.permission_effective(p_clinic,auth.uid(),'hospital.read')
         and g.valid_until>clock_timestamp()
     ) then
    raise exception 'explicit_permission_required';
  end if;
  select * into s from public.hospital_stays
    where clinic_id=p_clinic and id=p_stay;
  if not found then raise exception 'stay_not_found'; end if;
  select coalesce(jsonb_agg(
    (to_jsonb(e)-'value_text') ||
      jsonb_build_object('value',e.value_text,
                         'volume_ml',e.volume_ml::text,
                         'tvi_ml',e.tvi_ml::text,
                         'vtbi_ml',e.vtbi_ml::text)
    order by e.observed_at desc,e.id desc), '[]'::jsonb)
    into items
  from (
    select * from private.hospital_monitoring_events
    where clinic_id=p_clinic and stay_id=p_stay and patient_id=s.patient_id
    order by observed_at desc,id desc
    limit p_limit offset p_offset
  ) e;
  select exists(
    select 1 from private.hospital_monitoring_events
    where clinic_id=p_clinic and stay_id=p_stay and patient_id=s.patient_id
    order by observed_at desc,id desc
    limit 1 offset (p_offset+p_limit)
  ) into more;
  return jsonb_build_object(
    'schema_version',1,'clinic_id',p_clinic,'stay_id',p_stay,
    'patient_id',s.patient_id,'records',items,'has_more',more
  );
end
$fn$;

create function public.hospital_monitoring_append(
  p_clinic uuid, p_stay uuid, p_patient uuid, p_data jsonb, p_operation text
) returns uuid language plpgsql security definer set search_path='' as $fn$
declare
  s public.hospital_stays;
  grant_id uuid;
  fp jsonb;
  receipt uuid;
  at_time timestamptz;
  event_kind text;
  event_code text;
  event_status text;
  previous uuid;
  key text;
  amount numeric;
  tvi numeric;
  vtbi numeric;
begin
  perform 1 from public.clinics where id=p_clinic for update;
  perform private.hospital_order_permission(p_clinic,'hospital.read',null,false);
  grant_id=private.hospital_order_permission(p_clinic,'hospital.report',null,false);
  select * into s from public.hospital_stays
    where clinic_id=p_clinic and id=p_stay and patient_id=p_patient for update;
  if not found then raise exception 'stay_patient_not_found'; end if;
  -- Recheck after any wait on clinic/stay locks.
  perform private.hospital_order_permission(p_clinic,'hospital.read',null,false);
  grant_id=private.hospital_order_permission(p_clinic,'hospital.report',null,false);
  if jsonb_typeof(p_data) is distinct from 'object'
     or exists (select 1 from jsonb_object_keys(p_data) k
        where k not in ('kind','code','status','observed_at','value','unit',
          'volume_ml','method_code','method_description','device_id',
          'tvi_ml','vtbi_ml','notes','replaces_id','correction_reason')) then
    raise exception 'invalid_monitoring_data';
  end if;
  foreach key in array array['kind','code','observed_at'] loop
    if jsonb_typeof(p_data->key) is distinct from 'string' then
      raise exception 'invalid_monitoring_data';
    end if;
  end loop;
  foreach key in array array['status','value','unit','volume_ml',
      'method_code','method_description','device_id','tvi_ml','vtbi_ml',
      'notes','replaces_id','correction_reason'] loop
    if p_data ? key and jsonb_typeof(p_data->key) is distinct from 'string' then
      raise exception 'invalid_monitoring_data';
    end if;
  end loop;
  event_kind=p_data->>'kind';
  event_code=p_data->>'code';
  event_status=p_data->>'status';
  at_time=private.clinical_time(p_data->>'observed_at');
  if at_time<s.admitted_at or at_time>clock_timestamp() then
    raise exception 'invalid_monitoring_time';
  end if;
  foreach key in array array['volume_ml','tvi_ml','vtbi_ml'] loop
    if p_data ? key and (p_data->>key) !~ '^\d{1,12}(\.\d{1,6})?$' then
      raise exception 'exact_monitoring_volume_required';
    end if;
  end loop;
  amount=(p_data->>'volume_ml')::numeric;
  tvi=(p_data->>'tvi_ml')::numeric;
  vtbi=(p_data->>'vtbi_ml')::numeric;
  if
    not (
      (event_kind='observation'
        and event_code ~ '^T19-(0[1-9]|1[0-9]|20)$'
        and event_status in ('measured','estimated','absent')
        and amount is null and tvi is null and vtbi is null
        and ((event_status='absent' and not (p_data ? 'value') and not (p_data ? 'unit'))
          or (event_status<>'absent' and nullif(btrim(p_data->>'value'),'') is not null)))
      or
      (event_kind='fluid'
        and event_code in ('infusion','medication','flush','enteral','oral','urine',
          'vomit','diarrhea','drainage','gastricResidual','other')
        and event_status in ('measured','estimated','absent')
        and not (p_data ? 'value') and not (p_data ? 'unit')
        and tvi is null and vtbi is null
        and ((event_status='absent' and amount is null)
          or (event_status<>'absent' and amount is not null)))
      or
      (event_kind='device_volumes' and event_code='device_volumes'
        and not (p_data ? 'status') and not (p_data ? 'value')
        and not (p_data ? 'unit') and amount is null
        and not (p_data ? 'method_code') and not (p_data ? 'method_description')
        and nullif(btrim(p_data->>'device_id'),'') is not null
        and (tvi is not null or vtbi is not null))
    ) then
    raise exception 'invalid_monitoring_fields';
  end if;
  if p_data ? 'method_code' and (p_data->>'method_code') !~ '^T20-0[1-9]$' then
    raise exception 'invalid_monitoring_method';
  end if;
  if length(coalesce(p_data->>'value',''))>2000
     or length(coalesce(p_data->>'unit',''))>40
     or length(coalesce(p_data->>'method_description',''))>300
     or length(coalesce(p_data->>'device_id',''))>120
     or length(coalesce(p_data->>'notes',''))>4000 then
    raise exception 'monitoring_text_too_long';
  end if;
  previous=(p_data->>'replaces_id')::uuid;
  if previous is null and p_data ? 'correction_reason'
     or previous is not null and
        nullif(btrim(p_data->>'correction_reason'),'') is null then
    raise exception 'correction_reason_required';
  end if;
  if previous is not null and not exists(
    select 1 from private.hospital_monitoring_events
    where id=previous and clinic_id=p_clinic and stay_id=p_stay
      and patient_id=p_patient and actor_id=auth.uid()
  ) then
    raise exception 'own_monitoring_correction_required';
  end if;
  fp=jsonb_build_object('kind','hospital_monitoring','stay',p_stay,
                        'patient',p_patient,'data',p_data);
  receipt=private.vet_receipt(p_clinic,p_operation,fp);
  if receipt is not null then return receipt; end if;
  if s.discharged_at is not null then raise exception 'stay_inactive'; end if;
  if previous is not null and exists(
    select 1 from private.hospital_monitoring_events where replaces_id=previous
  ) then
    raise exception 'monitoring_already_corrected';
  end if;
  insert into private.hospital_monitoring_events(
    clinic_id,stay_id,patient_id,kind,code,status,observed_at,
    value_text,unit,volume_ml,method_code,method_description,device_id,
    tvi_ml,vtbi_ml,notes,actor_id,permission_grant_id,replaces_id,correction_reason
  ) values (
    p_clinic,p_stay,p_patient,event_kind,event_code,event_status,at_time,
    nullif(btrim(p_data->>'value'),''),nullif(btrim(p_data->>'unit'),''),
    amount,nullif(btrim(p_data->>'method_code'),''),
    nullif(btrim(p_data->>'method_description'),''),
    nullif(btrim(p_data->>'device_id'),''),tvi,vtbi,
    nullif(btrim(p_data->>'notes'),''),auth.uid(),grant_id,previous,
    nullif(btrim(p_data->>'correction_reason'),'')
  ) returning id into receipt;
  insert into private.vet_operation_receipts
    values(auth.uid(),p_clinic,p_operation,fp,receipt);
  perform private.permission_event(p_clinic,'hospital_monitoring_added',receipt,
    jsonb_build_object('stay_id',p_stay,'patient_id',p_patient,
      'permission_grant_id',grant_id,'replaces_id',previous));
  return receipt;
end
$fn$;

revoke all on function
  public.hospital_monitoring_list(uuid,uuid,integer,integer),
  public.hospital_monitoring_append(uuid,uuid,uuid,jsonb,text)
  from public,anon,service_role;
grant execute on function
  public.hospital_monitoring_list(uuid,uuid,integer,integer),
  public.hospital_monitoring_append(uuid,uuid,uuid,jsonb,text)
  to authenticated;
select private.beta_install_guards();
notify pgrst,'reload schema';
commit;
