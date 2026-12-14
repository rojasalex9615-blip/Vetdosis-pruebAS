-- Proposal only. Does not change patient creation or require ID information.
begin;
create table private.vet_patient_identification (
  patient_id uuid primary key references public.vet_patients(id),
  version bigint not null check (version > 0),
  fields jsonb not null check (jsonb_typeof(fields) = 'object')
);
alter table private.vet_patient_identification enable row level security;
revoke all on private.vet_patient_identification from public,anon,authenticated;

create function public.vet_patient_identification(
  p_clinic uuid, p_patient uuid, p_fields jsonb default null, p_expected_version bigint default null
) returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  current_id private.vet_patient_identification;
  v_actor uuid := auth.uid();
  g uuid;
  name text;
  value jsonb;
  cleaned jsonb := '{}'::jsonb;
  maximum integer;
begin
  if v_actor is null then raise exception 'patient_identification_denied'; end if;
  if p_fields is not null then
    -- Use the same clinic lock as patient registration and permission changes.
    perform 1 from public.clinics where id=p_clinic for update;
  end if;
  if private.permission_effective(p_clinic,v_actor,'patient.read') is null
     or not exists(select 1 from public.vet_patients where id=p_patient and clinic_id=p_clinic) then
    raise exception 'patient_identification_denied';
  end if;
  g := private.permission_require(p_clinic,'patient.write');
  if not exists(select 1 from private.member_permission_grants where id=g and valid_until>clock_timestamp()) then
    raise exception 'patient_identification_denied';
  end if;
  perform public.beta_access_check(p_fields is not null,p_clinic);
  select * into current_id from private.vet_patient_identification where patient_id=p_patient;
  if p_fields is null then
    return jsonb_build_object('version',coalesce(current_id.version,0),
      'fields',coalesce(current_id.fields,'{}'::jsonb));
  end if;
  if p_expected_version is null or jsonb_typeof(p_fields) <> 'object'
     or octet_length(p_fields::text)>4096 then raise exception 'invalid_patient_identification'; end if;
  for name,value in select key, val from jsonb_each(p_fields) as e(key,val) loop
    maximum := case name
      when 'registry_reference' then 120 when 'microchip' then 120
      when 'tag_reference' then 120 when 'other_id' then 120
      when 'coat_color' then 120 when 'distinguishing_marks' then 350
      else null end;
    if maximum is null or jsonb_typeof(value) <> 'string'
       or length(btrim(value #>> '{}'))>maximum then
      raise exception 'invalid_patient_identification';
    end if;
    if length(btrim(value #>> '{}'))>0 then
      cleaned := cleaned || jsonb_build_object(name,btrim(value #>> '{}'));
    end if;
  end loop;
  if coalesce(current_id.fields,'{}'::jsonb) = cleaned then
    -- Replaying an already-completed identical request makes no new version.
    return jsonb_build_object('version',coalesce(current_id.version,0),'fields',cleaned);
  end if;
  if coalesce(current_id.version,0) <> p_expected_version then
    raise exception 'patient_identification_conflict';
  end if;
  insert into private.vet_patient_identification
    values(p_patient,coalesce(current_id.version,0)+1,cleaned)
  on conflict (patient_id) do update set version=excluded.version,fields=excluded.fields
  returning * into current_id;
  -- Audit only the update itself, not the identifying values.
  insert into public.audit_log(clinic_id,actor_id,action,entity_id)
    values(p_clinic,v_actor,'patient_identification_saved',p_patient::text);
  return jsonb_build_object('version',current_id.version,'fields',current_id.fields);
end;
$$;
revoke all on function public.vet_patient_identification(uuid,uuid,jsonb,bigint) from public,anon,authenticated;
grant execute on function public.vet_patient_identification(uuid,uuid,jsonb,bigint) to authenticated;
commit;
