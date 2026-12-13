-- Candidate only. Requires 22_dose_calculations.sql. Review before applying.
-- No source data, grants, existing rows, RLS or receipts are changed.
begin;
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

create or replace function public.record_vet_dose_calculation(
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
commit;
