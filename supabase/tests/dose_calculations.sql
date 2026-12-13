-- Isolated synthetic identities/patients. Never run against Supabase.
create function pg_temp.assert_true(v boolean,msg text) returns void language plpgsql as $$begin if v is distinct from true then raise exception 'ASSERT: %',msg;end if;end$$;
create function pg_temp.expect_error(sql text,expected text) returns void language plpgsql as $$begin
 begin execute sql;exception when others then if position(expected in sqlerrm)>0 then return;end if;raise;end;
 raise exception 'Expected rejection: %',expected;
end$$;
insert into auth.users(id,email,email_confirmed_at) values
('00000000-0000-0000-0000-000000000910','dose-owner@example.test',now()),
('00000000-0000-0000-0000-000000000911','dose-author@example.test',now()),
('00000000-0000-0000-0000-000000000912','dose-reader@example.test',now()),
('00000000-0000-0000-0000-000000000913','dose-verifier@example.test',now());
insert into private.platform_admins(user_id) values('00000000-0000-0000-0000-000000000913');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000910',false);
select public.create_clinic('Synthetic dose clinic A') as clinic \gset
select public.create_clinic('Synthetic dose clinic B') as other \gset
select set_config('dose.clinic',:'clinic',false);
insert into public.clinic_members(clinic_id,user_id,role) values
(:'clinic','00000000-0000-0000-0000-000000000911','mvz'),(:'clinic','00000000-0000-0000-0000-000000000912','auxiliar');
insert into public.vet_patients(clinic_id,name,species,sex,created_by) values
(:'clinic','Synthetic dose patient','Perro','sin especificar',auth.uid()) returning id as patient \gset
select set_config('dose.patient',:'patient',false);
insert into public.vet_patients(clinic_id,name,species,sex,created_by) values
(:'other','Other synthetic patient','Perro','sin especificar',auth.uid()) returning id as other_patient \gset
select set_config('dose.other_patient',:'other_patient',false);
insert into public.vet_patients(clinic_id,name,species,sex,created_by) values(:'clinic','Synthetic other species','Felino','sin especificar',auth.uid()) returning id as wrong_species \gset
select set_config('dose.wrong_species',:'wrong_species',false);
insert into public.professional_profiles(clinic_id,user_id) values(:'clinic','00000000-0000-0000-0000-000000000911');
insert into private.professional_profile_versions(profile_id,version,name,license,created_by)
select id,1,'Profesional sintético','SYN-ONLY',user_id from public.professional_profiles where clinic_id=:'clinic';
select private.professional_record_external(v.id,'00000000-0000-0000-0000-000000000913',clock_timestamp(),repeat('f',64),'Synthetic isolated evidence',clock_timestamp()+interval '1 day')
from private.professional_profile_versions v join public.professional_profiles p on p.id=v.profile_id where p.clinic_id=:'clinic';
set role authenticated;
select pg_temp.expect_error($q$select public.vet_dose_calculation_workspace(current_setting('dose.clinic')::uuid,current_setting('dose.patient')::uuid)$q$,'explicit_permission_required');
select public.permission_grant(:'clinic','00000000-0000-0000-0000-000000000911','backup.export',null,clock_timestamp()+interval '1 day','Synthetic');
select public.permission_grant(:'clinic','00000000-0000-0000-0000-000000000911','patient.read',null,clock_timestamp()+interval '1 day','Synthetic');
select public.permission_grant(:'clinic','00000000-0000-0000-0000-000000000911','clinical.read',null,clock_timestamp()+interval '1 day','Synthetic');
select public.permission_grant(:'clinic','00000000-0000-0000-0000-000000000911','dose.record',null,clock_timestamp()+interval '1 day','Synthetic') as write_grant \gset
select public.permission_grant(:'clinic','00000000-0000-0000-0000-000000000912','patient.read',null,clock_timestamp()+interval '1 day','Synthetic');
select public.permission_grant(:'clinic','00000000-0000-0000-0000-000000000912','clinical.read',null,clock_timestamp()+interval '1 day','Synthetic') as reader_grant \gset
select pg_temp.expect_error(format('select public.permission_grant(%L,''00000000-0000-0000-0000-000000000910'',''dose.record'',null,clock_timestamp()+interval ''1 day'',''Synthetic'')',:'clinic'),'verified_professional_required');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000911',false);
select set_config('dose.payload',jsonb_build_object('pauta_id','SYN-MASS','selected_species','Perro','catalog_version','test-v1','source_snapshot',(select to_jsonb(p) from public.vetdosis_farmacologico_pautas p where id='SYN-MASS'),'peso_kg','5','concentracion_mg_ml','10','resultado_mg','999999 mg','created_by','00000000-0000-0000-0000-000000000912')::text,false);
set role authenticated;
select public.record_vet_dose_calculation(:'clinic',:'patient',current_setting('dose.payload')::jsonb,repeat('a',48)) as saved \gset
select pg_temp.assert_true((:'saved'::jsonb->>'resultado_min')='12.5' and (:'saved'::jsonb->>'resultado_max')='25','server recalculates exact mass range');
select pg_temp.assert_true((:'saved'::jsonb->>'created_by')=auth.uid()::text,'author comes from session');
select pg_temp.assert_true((:'saved'::jsonb->>'created_by_label')='Profesional sintético','author display snapshot');
select pg_temp.assert_true((:'saved'::jsonb->>'volumen_min')::numeric=1.25,'mass converts with declared concentration');
select pg_temp.assert_true(public.record_vet_dose_calculation(:'clinic',:'patient',current_setting('dose.payload')::jsonb,repeat('a',48))->>'id'=:'saved'::jsonb->>'id','retry returns original receipt');
select pg_temp.assert_true(jsonb_array_length(public.vet_dose_calculation_workspace(:'clinic',:'patient')->'records')=1,'one record after retry');
select pg_temp.expect_error($q$select public.record_vet_dose_calculation(current_setting('dose.clinic')::uuid,current_setting('dose.patient')::uuid,current_setting('dose.payload')::jsonb||'{"peso_kg":"6"}',repeat('a',48))$q$,'operation_payload_changed');
select pg_temp.expect_error($q$select public.record_vet_dose_calculation(current_setting('dose.clinic')::uuid,current_setting('dose.wrong_species')::uuid,current_setting('dose.payload')::jsonb,repeat('b',48))$q$,'dose_patient_species_mismatch');
select pg_temp.expect_error($q$select public.record_vet_dose_calculation(current_setting('dose.clinic')::uuid,current_setting('dose.other_patient')::uuid,current_setting('dose.payload')::jsonb,repeat('b',48))$q$,'patient_wrong_clinic');
select pg_temp.expect_error($q$select public.record_vet_dose_calculation(current_setting('dose.clinic')::uuid,current_setting('dose.patient')::uuid,current_setting('dose.payload')::jsonb||'{"selected_species":"Gato"}',repeat('b',48))$q$,'dose_species_required');
select pg_temp.expect_error($q$select public.record_vet_dose_calculation(current_setting('dose.clinic')::uuid,current_setting('dose.patient')::uuid,jsonb_set(current_setting('dose.payload')::jsonb,'{source_snapshot,autor}','"Otro"'),repeat('b',48))$q$,'dose_source_changed');
select pg_temp.expect_error($q$select public.record_vet_dose_calculation(current_setting('dose.clinic')::uuid,current_setting('dose.patient')::uuid,current_setting('dose.payload')::jsonb||'{"peso_kg":"0"}',repeat('b',48))$q$,'invalid_weight');
select pg_temp.expect_error('select * from public.vet_dose_calculations','permission denied');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000910',false);
select pg_temp.assert_true(jsonb_array_length((private.clinic_snapshot(:'clinic')::jsonb)#>'{tables,vet_dose_calculations}')=1,'backup contains saved calculation');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000911',false);
select set_config('dose.volume',jsonb_build_object('pauta_id','SYN-VOL','selected_species','Perro','catalog_version','test-v1','source_snapshot',(select to_jsonb(p) from public.vetdosis_farmacologico_pautas p where id='SYN-VOL'),'peso_kg','5')::text,false);
set role authenticated;
select public.record_vet_dose_calculation(:'clinic',:'patient',current_setting('dose.volume')::jsonb,repeat('c',48)) as volume \gset
select pg_temp.assert_true(:'volume'::jsonb->>'resultado_unidad'='mL' and (:'volume'::jsonb->>'resultado_min')::numeric=2.5,'mL/kg stays volume');
select pg_temp.expect_error($q$select public.record_vet_dose_calculation(current_setting('dose.clinic')::uuid,current_setting('dose.patient')::uuid,current_setting('dose.volume')::jsonb||'{"concentracion_mg_ml":"10"}',repeat('d',48))$q$,'invalid_concentration');
reset role;
-- In a rolled-back transaction, isolate the read/export beta mode contract.
begin;
create or replace function private.beta_mode(p_build bigint default null,p_clinic uuid default null,p_require_member boolean default true)
returns jsonb language sql stable security definer set search_path='' as $$select '{"mode":"read_export"}'::jsonb$$;
update private.beta_policy set enforcement_enabled=true;
set role authenticated;
select pg_temp.assert_true(not(public.vet_dose_calculation_workspace(:'clinic',:'patient')->>'can_record')::boolean,'read/export beta cannot offer writing');
select pg_temp.expect_error($q$select public.record_vet_dose_calculation(current_setting('dose.clinic')::uuid,current_setting('dose.patient')::uuid,current_setting('dose.volume')::jsonb,repeat('f',48))$q$,'beta_read_export_only');
reset role;
rollback;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000912',false);
set role authenticated;
select pg_temp.assert_true(jsonb_array_length(public.vet_dose_calculation_workspace(:'clinic',:'patient')->'records')=2,'second authorized account reads records');
select pg_temp.assert_true(not(public.vet_dose_calculation_workspace(:'clinic',:'patient')->>'can_record')::boolean,'reader cannot write');
select pg_temp.expect_error($q$select public.record_vet_dose_calculation(current_setting('dose.clinic')::uuid,current_setting('dose.patient')::uuid,current_setting('dose.volume')::jsonb,repeat('e',48))$q$,'explicit_permission_required');
reset role;
-- Canonical source units and conditioned literals cannot be bypassed by
-- calling the RPC directly. All fixtures are synthetic, never clinical data.
reset role;
insert into public.synthetic_dose_sources(data)
select data || jsonb_build_object('id','SYN-UNSAFE-'||unit,'unidad_original',unit)
from public.synthetic_dose_sources cross join
 unnest(array['UI/kg','mmol/kg','g/kg','µg/kg','ng/kg','mg/kg (producto total)']) unit
where data->>'id'='SYN-MASS';
insert into public.synthetic_dose_sources(data)
select data || jsonb_build_object('id','SYN-UNSAFE-MISSING-'||n,'unidad_original',unit)
from public.synthetic_dose_sources cross join
 (values (1,null::text),(2,''::text),(3,'   '::text)) missing(n,unit)
where data->>'id'='SYN-MASS';
insert into public.synthetic_dose_sources(data)
select data || jsonb_build_object('id','SYN-LIMIT','dosis_original','2–4 (máx. 20 mg/día)')
from public.synthetic_dose_sources where data->>'id'='SYN-MASS';
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000911',false);
do $$declare source jsonb; payload jsonb; begin
 for source in select to_jsonb(p) from public.vetdosis_farmacologico_pautas p
   where p.id like 'SYN-UNSAFE-%' or p.id='SYN-LIMIT' loop
  payload=current_setting('dose.payload')::jsonb || jsonb_build_object(
    'pauta_id',source->>'id','source_snapshot',source);
  set local role authenticated;
  perform pg_temp.expect_error(format(
    'select public.record_vet_dose_calculation(%L::uuid,%L::uuid,%L::jsonb,%L)',
    current_setting('dose.clinic'),current_setting('dose.patient'),payload::text,
    repeat('f',48)), 'dose_source_requires_manual_review');
  reset role;
 end loop;
end$$;
reset role;
select pg_temp.assert_true(not has_function_privilege('authenticated',
 'private.dose_source_allows_arithmetic(jsonb)','execute'),'helper remains private');

select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000910',false);
set role authenticated;
select public.permission_revoke(:'write_grant','Synthetic revocation');
select public.permission_revoke(:'reader_grant','Synthetic revocation');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000911',false);
set role authenticated;
select pg_temp.expect_error($q$select public.record_vet_dose_calculation(current_setting('dose.clinic')::uuid,current_setting('dose.patient')::uuid,current_setting('dose.payload')::jsonb,repeat('a',48))$q$,'explicit_permission_required');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000912',false);
set role authenticated;
select pg_temp.expect_error($q$select public.vet_dose_calculation_workspace(current_setting('dose.clinic')::uuid,current_setting('dose.patient')::uuid)$q$,'explicit_permission_required');
reset role;
select 'Shared dose calculations: exact arithmetic, source binding, receipts and two-account isolation passed' as result;
