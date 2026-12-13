-- Revised integration of the historical dose-calculation candidate.
-- Requires explicit permissions (11A), clinical reading (13C), and the public
-- pharmacological views. Records arithmetic, never a prescription/application.
begin;
insert into private.permission_catalog(code,label,procedure_scoped,requires_professional)
values('dose.record','Guardar cálculos bibliográficos en expediente',false,true)
on conflict(code) do nothing;
create table public.vet_dose_calculations (
 id uuid primary key default gen_random_uuid(),
 clinic_id uuid not null references public.clinics(id),
 patient_id uuid not null references public.vet_patients(id),
 created_by uuid not null references auth.users(id),
 created_by_label text not null default '',
 created_at timestamptz not null default clock_timestamp(),
 catalog_version text not null,
 source_snapshot jsonb not null check(jsonb_typeof(source_snapshot)='object'),
 principio text not null,
 pauta_id text not null,
 especie text not null,
 peso_kg numeric not null check(peso_kg>0 and peso_kg<=100000),
 concentracion_mg_ml numeric check(concentracion_mg_ml>0 and concentracion_mg_ml<=1000000),
 resultado_min numeric not null check(resultado_min>0),
 resultado_max numeric not null check(resultado_max>=resultado_min),
 resultado_unidad text not null check(resultado_unidad in ('mg','mL')),
 volumen_min numeric,
 volumen_max numeric,
 permission_grant_id uuid not null references private.member_permission_grants(id),
 check((volumen_min is null and volumen_max is null) or
       (resultado_unidad='mg' and concentracion_mg_ml is not null and volumen_min>0 and volumen_max>=volumen_min))
);
create index vet_dose_calculations_patient on public.vet_dose_calculations(clinic_id,patient_id,created_at desc,id);
alter table public.vet_dose_calculations enable row level security;
revoke all on public.vet_dose_calculations from public,anon,authenticated;
create trigger beta_write_guard before insert or update or delete on public.vet_dose_calculations
for each row execute function private.beta_write_guard();

create function private.dose_calculation_json(r public.vet_dose_calculations)
returns jsonb language sql immutable set search_path='' as $$
 select to_jsonb(r)||jsonb_build_object('peso_kg',r.peso_kg::text,
 'concentracion_mg_ml',r.concentracion_mg_ml::text,
 'resultado_min',r.resultado_min::text,'resultado_max',r.resultado_max::text,
 'volumen_min',r.volumen_min::text,'volumen_max',r.volumen_max::text);
$$;
revoke all on function private.dose_calculation_json(public.vet_dose_calculations) from public,anon,authenticated;

create function private.dose_species_key(value text) returns text
language sql immutable set search_path='' as $$
 select case when k in ('perro','perros','canino','caninos') then 'perro'
 when k in ('gato','gatos','felino','felinos') then 'gato'
 when k in ('caballo','caballos','equino','equinos') then 'equino'
 when k in ('bovino','bovinos','bovina','bovinas') then 'bovino'
 when k in ('conejo','conejos') then 'conejo'
 when k in ('cuyo','cuyos','cuy','cobayo','cobaya','conejillodeindias') then 'cuyo'
 when k in ('huron','hurones') then 'huron'
 when k in ('reptil','reptiles') then 'reptil' else k end
 from (select regexp_replace(translate(lower(btrim(value)),'áéíóúüñ','aeiouun'),'[^a-z]','','g') k) x;
$$;
revoke all on function private.dose_species_key(text) from public,anon,authenticated;

-- These are intentional authenticated RPC endpoints. Direct table access is
-- revoked. Every call revalidates clinic, patient and explicit grants; creation
-- serializes with permission/membership changes and professional revocation.
-- Pure eligibility check for the existing mg/mL persistence contract.
-- Units and conditional literals remain documentary; do not infer a conversion
-- or choose a maximum/alternative that the structured payload does not encode.
create or replace function private.dose_source_allows_arithmetic(source jsonb)
returns boolean language sql immutable security invoker set search_path='' as $$
 select coalesce(
   source->>'base_calculo' in ('masa','volumen')
   and source->>'dosis_min' is not null
   and (
     nullif(btrim(source->>'unidad_original'),'') is not null
     and regexp_replace(lower(source->>'unidad_original'),'[[:space:]]','','g') =
       case source->>'base_calculo' when 'masa' then 'mg/kg' else 'ml/kg' end
   )
   and (
     nullif(btrim(source->>'dosis_original'),'') is null
     or btrim(regexp_replace(btrim(source->>'dosis_original'),
       '[[:space:]]*'||case source->>'base_calculo' when 'masa' then 'mg' else 'ml' end||
       '[[:space:]]*/[[:space:]]*kg$','','i')) ~*
       '^[0-9]+([.,][0-9]+)?[[:space:]]*((-|–|—|a)[[:space:]]*[0-9]+([.,][0-9]+)?)?$'
   ),false);
$$;
revoke all on function private.dose_source_allows_arithmetic(jsonb) from public,anon,authenticated;

create function public.record_vet_dose_calculation(
 p_clinic_id uuid,p_patient_id uuid,p_calculation jsonb,p_operation_id text
) returns jsonb
language plpgsql volatile security definer set search_path='' as $$
declare
 result public.vet_dose_calculations; receipt uuid; grant_id uuid; fp jsonb;
 source jsonb; supplied jsonb; version text; drug text; weight numeric;
 concentration numeric; low numeric; high numeric; unit text; species text; patient_species text;
begin
 if auth.uid() is null then raise exception 'authentication_required';end if;
 perform 1 from public.clinics where id=p_clinic_id for update;
 perform 1 from public.clinic_members where clinic_id=p_clinic_id and user_id=auth.uid() for share;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text,9061));
 if not private.beta_read_allowed() then raise exception 'beta_access_denied';end if;
 perform private.permission_require(p_clinic_id,'patient.read');
 perform private.permission_require(p_clinic_id,'clinical.read');
 grant_id=private.permission_require(p_clinic_id,'dose.record');
 if not private.clinical_professional_at(p_clinic_id,auth.uid(),clock_timestamp()) then
  raise exception 'verified_professional_required';end if;
 if exists(select 1 from private.member_permission_grants g where
   g.id in (grant_id,private.permission_effective(p_clinic_id,auth.uid(),'patient.read'),
     private.permission_effective(p_clinic_id,auth.uid(),'clinical.read')) and g.valid_until<=clock_timestamp()) then
  raise exception 'explicit_permission_required';end if;
 if not exists(select 1 from public.vet_patients where id=p_patient_id and clinic_id=p_clinic_id) then
  raise exception 'patient_wrong_clinic';end if;
 if jsonb_typeof(p_calculation) is distinct from 'object' or octet_length(p_calculation::text)>32000 then
  raise exception 'invalid_dose_calculation';end if;
 fp=jsonb_build_object('kind','bibliographic_dose','patient',p_patient_id,'payload',p_calculation);
 receipt=private.vet_receipt(p_clinic_id,p_operation_id,fp);
 if receipt is not null then
  select * into strict result from public.vet_dose_calculations where id=receipt and clinic_id=p_clinic_id and patient_id=p_patient_id;
  return private.dose_calculation_json(result);
 end if;
 select to_jsonb(p) into source from public.vetdosis_farmacologico_pautas p where p.id=p_calculation->>'pauta_id';
 supplied=p_calculation->'source_snapshot';
 select v.version into version from public.vetdosis_farmacologico_version v where v.id=1;
 if source is null or jsonb_typeof(supplied) is distinct from 'object'
    or p_calculation->>'catalog_version' is distinct from version
    or (source-'dosis_min'-'dosis_max') is distinct from (supplied-'dosis_min'-'dosis_max')
    or (source->>'dosis_min')::numeric is distinct from (supplied->>'dosis_min')::numeric
    or (source->>'dosis_max')::numeric is distinct from (supplied->>'dosis_max')::numeric then
  raise exception 'dose_source_changed';end if;
 if coalesce(source->>'base_calculo','') not in ('masa','volumen') or source->>'dosis_min' is null then
  raise exception 'dose_not_calculable';end if;
 if not private.dose_source_allows_arithmetic(source) then
  raise exception 'dose_source_requires_manual_review';end if;
 species=p_calculation->>'selected_species';
 if species is null or not coalesce(source->'especies' ? species,false) then raise exception 'dose_species_required';end if;
 select p.species into patient_species from public.vet_patients p where p.id=p_patient_id and p.clinic_id=p_clinic_id;
 if private.dose_species_key(patient_species) is distinct from private.dose_species_key(species) then
  raise exception 'dose_patient_species_mismatch';end if;
 if jsonb_typeof(p_calculation->'peso_kg') is distinct from 'string'
  or p_calculation->>'peso_kg' !~ '^\d{1,12}([.]\d{1,9})?$' then raise exception 'invalid_weight';end if;
 weight=(p_calculation->>'peso_kg')::numeric;
 if weight<=0 or weight>100000 then raise exception 'invalid_weight';end if;
 if p_calculation->'concentracion_mg_ml' is not null and p_calculation->'concentracion_mg_ml'<>'null'::jsonb then
  if jsonb_typeof(p_calculation->'concentracion_mg_ml') is distinct from 'string'
    or p_calculation->>'concentracion_mg_ml' !~ '^\d{1,12}([.]\d{1,9})?$' then raise exception 'invalid_concentration';end if;
  concentration=(p_calculation->>'concentracion_mg_ml')::numeric;
  if concentration<=0 or concentration>1000000 or source->>'base_calculo'<>'masa' then raise exception 'invalid_concentration';end if;
 end if;
 low=(source->>'dosis_min')::numeric*weight;
 high=coalesce(source->>'dosis_max',source->>'dosis_min')::numeric*weight;
 if low<=0 or high<low then raise exception 'dose_not_calculable';end if;
 unit=case when source->>'base_calculo'='masa' then 'mg' else 'mL' end;
 select p.principio_activo into strict drug from public.vetdosis_farmacologico_principios p where p.id=source->>'id_farmaco';
 insert into public.vet_dose_calculations(clinic_id,patient_id,created_by,created_by_label,catalog_version,source_snapshot,
  principio,pauta_id,especie,peso_kg,concentracion_mg_ml,resultado_min,resultado_max,resultado_unidad,
  volumen_min,volumen_max,permission_grant_id)
 values(p_clinic_id,p_patient_id,auth.uid(),coalesce((select v.name from private.professional_profile_versions v join public.professional_profiles p on p.id=v.profile_id where p.clinic_id=p_clinic_id and p.user_id=auth.uid() order by v.created_at desc,v.id desc limit 1),''),version,source,drug,source->>'id',species,weight,concentration,
  low,high,unit,case when concentration is not null then low/concentration end,
  case when concentration is not null then high/concentration end,grant_id) returning * into result;
 insert into private.vet_operation_receipts values(auth.uid(),p_clinic_id,p_operation_id,fp,result.id);
 insert into public.audit_log(clinic_id,actor_id,action,entity_id,details)
 values(p_clinic_id,auth.uid(),'bibliographic_dose_recorded',result.id,jsonb_build_object('patient_id',p_patient_id,'pauta_id',source->>'id'));
 return private.dose_calculation_json(result);
end$$;
revoke all on function public.record_vet_dose_calculation(uuid,uuid,jsonb,text) from public,anon;
grant execute on function public.record_vet_dose_calculation(uuid,uuid,jsonb,text) to authenticated;

create function public.vet_dose_calculation_workspace(p_clinic_id uuid,p_patient_id uuid,p_limit integer default 50)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not private.beta_read_allowed() then raise exception 'beta_access_denied';end if;
 perform private.permission_require(p_clinic_id,'patient.read');
 perform private.permission_require(p_clinic_id,'clinical.read');
 if not exists(select 1 from public.vet_patients where id=p_patient_id and clinic_id=p_clinic_id) then
  raise exception 'patient_wrong_clinic';end if;
 return jsonb_build_object('schema_version',1,'clinic_id',p_clinic_id,'patient_id',p_patient_id,
 'can_record',(not(select enforcement_enabled from private.beta_policy) or private.beta_mode(null,p_clinic_id)->>'mode' in ('internal','active','sponsor_grace'))
   and private.permission_effective(p_clinic_id,auth.uid(),'dose.record') is not null
   and private.clinical_professional_at(p_clinic_id,auth.uid(),clock_timestamp()),
 'records',coalesce((select jsonb_agg(private.dose_calculation_json(r.c) order by (r.c).created_at desc,(r.c).id) from
  (select c from public.vet_dose_calculations c where clinic_id=p_clinic_id and patient_id=p_patient_id
   order by created_at desc,id limit least(greatest(coalesce(p_limit,50),1),200)) r),'[]'::jsonb));
end$$;
revoke all on function public.vet_dose_calculation_workspace(uuid,uuid,integer) from public,anon;
grant execute on function public.vet_dose_calculation_workspace(uuid,uuid,integer) to authenticated;
-- Keep the established snapshot authorization and add these append-only rows.
do $$begin
 if to_regprocedure('private.clinic_snapshot(uuid)') is not null then
  if to_regprocedure('private.clinic_snapshot_before_shared_doses(uuid)') is null then
   execute replace(pg_get_functiondef('private.clinic_snapshot(uuid)'::regprocedure),
    'FUNCTION private.clinic_snapshot(', 'FUNCTION private.clinic_snapshot_before_shared_doses(');
  end if;
  revoke all on function private.clinic_snapshot_before_shared_doses(uuid) from public,anon,authenticated;
  execute $body$create or replace function private.clinic_snapshot(p_clinic uuid) returns text
  language plpgsql security definer set search_path='' as $fn$
  declare result jsonb; rows jsonb;
  begin
   result=private.clinic_snapshot_before_shared_doses(p_clinic)::jsonb;
   select coalesce(jsonb_agg(private.dose_calculation_json(c)),'[]'::jsonb) into rows
    from public.vet_dose_calculations c where c.clinic_id=p_clinic;
   return jsonb_set(result,array['tables','vet_dose_calculations'],rows,true)::text;
  end;$fn$ $body$;
  revoke all on function private.clinic_snapshot(uuid) from public,anon,authenticated;
 end if;
end$$;
notify pgrst,'reload schema';
commit;
