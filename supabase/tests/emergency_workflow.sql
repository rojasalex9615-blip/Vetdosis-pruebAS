begin;
-- Isolated synthetic records; no professional approval or patient data for real accounts.
create function pg_temp.assert_true(v boolean,msg text) returns void language plpgsql as $$begin if v is distinct from true then raise exception 'ASSERT: %',msg;end if;end$$;
create function pg_temp.expect_error(sql text,expected text) returns void language plpgsql as $$begin
 begin execute sql;exception when others then if position(expected in sqlerrm)>0 then return;end if;raise;end;
 raise exception 'Expected rejection: %',expected;
end$$;
insert into auth.users(id,email,email_confirmed_at) values
 ('00000000-0000-0000-0000-000000000110','clinical-admin@example.test',now()),
 ('00000000-0000-0000-0000-000000000111','clinical-professional@example.test',now()),
 ('00000000-0000-0000-0000-000000000112','clinical-observer@example.test',now()),
 ('00000000-0000-0000-0000-000000000113','clinical-other@example.test',now()),
 ('00000000-0000-0000-0000-000000000114','clinical-platform@example.test',now());
insert into private.platform_admins(user_id) values('00000000-0000-0000-0000-000000000114');
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000110',false);
select set_config('test.clinic',(public.create_clinic('Synthetic clinical permission A'))::text,true);
select set_config('test.clinic',current_setting('test.clinic'),true);
insert into public.clinic_members(clinic_id,user_id,role) values(current_setting('test.clinic')::uuid,'00000000-0000-0000-0000-000000000111','mvz'),(current_setting('test.clinic')::uuid,'00000000-0000-0000-0000-000000000112','auxiliar');
with inserted as (insert into public.vet_patients(clinic_id,name,species,sex,created_by) values(current_setting('test.clinic')::uuid,'Synthetic clinical patient','synthetic','sin especificar',auth.uid()) returning id) select set_config('test.patient',id::text,true) from inserted;
with inserted as (insert into public.form_templates(clinic_id,created_by) values(current_setting('test.clinic')::uuid,auth.uid()) returning id) select set_config('test.template',id::text,true) from inserted;
with inserted as (insert into public.form_template_versions(template_id,clinic_id,version,schema,reason,created_by) values(current_setting('test.template')::uuid,current_setting('test.clinic')::uuid,1,'{"type":"clinical_history"}','Synthetic fixture',auth.uid()) returning id) select set_config('test.version',id::text,true) from inserted;
with inserted as (insert into public.form_documents(clinic_id,patient_id,version_id,responsible_id,values,branding,snapshot,created_by) values(current_setting('test.clinic')::uuid,current_setting('test.patient')::uuid,current_setting('test.version')::uuid,'00000000-0000-0000-0000-000000000111','{}','{}','{}',auth.uid()) returning id) select set_config('test.doc',id::text,true) from inserted;
with inserted as (insert into public.clinical_cases(clinic_id,patient_id,document_id,responsible_id,kind,title,reason,clinical_date) values(current_setting('test.clinic')::uuid,current_setting('test.patient')::uuid,current_setting('test.doc')::uuid,'00000000-0000-0000-0000-000000000111','clinical_history','Synthetic case','Synthetic reason',current_date) returning id) select set_config('test.case_id',id::text,true) from inserted;
select set_config('test.case',current_setting('test.case_id'),true);
insert into public.case_staff_assignments(clinic_id,case_id,person_id,role) values(current_setting('test.clinic')::uuid,current_setting('test.case_id')::uuid,'00000000-0000-0000-0000-000000000111','responsable');
set role authenticated;
select pg_temp.expect_error($q$select public.clinical_case_snapshot(current_setting('test.case')::uuid)$q$,'clinical_access_denied');
select pg_temp.expect_error($q$select public.permission_grant(current_setting('test.clinic')::uuid,'00000000-0000-0000-0000-000000000111','clinical.authorize',null,now()+interval '1 day','Synthetic')$q$,'verified_professional_required');
select set_config('test.procedure',(public.permission_procedure_set(current_setting('test.clinic')::uuid,null,'Synthetic observation type',true))::text,true);
select set_config('test.other_procedure',(public.permission_procedure_set(current_setting('test.clinic')::uuid,null,'Synthetic other type',true))::text,true);
select public.permission_set_job(current_setting('test.clinic')::uuid,'00000000-0000-0000-0000-000000000112','MVZ');
select public.permission_grant(current_setting('test.clinic')::uuid,'00000000-0000-0000-0000-000000000111','clinical.read',null,now()+interval '1 day','Synthetic read');
select public.permission_grant(current_setting('test.clinic')::uuid,'00000000-0000-0000-0000-000000000111','patient.read',null,now()+interval '1 day','Synthetic read');
select public.permission_grant(current_setting('test.clinic')::uuid,'00000000-0000-0000-0000-000000000112','patient.read',null,now()+interval '1 day','Synthetic administrative read');
reset role;
with inserted as (insert into public.professional_profiles(clinic_id,user_id) values(current_setting('test.clinic')::uuid,'00000000-0000-0000-0000-000000000111') returning id) select set_config('test.profile',id::text,true) from inserted;
with inserted as (insert into private.professional_profile_versions(profile_id,version,name,license,created_by) values(current_setting('test.profile')::uuid,1,'Synthetic professional','SYNTHETIC-ONLY','00000000-0000-0000-0000-000000000111') returning id) select set_config('test.profile_version',id::text,true) from inserted;
select set_config('test.verification',(private.professional_record_external(current_setting('test.profile_version')::uuid,'00000000-0000-0000-0000-000000000114',statement_timestamp(),repeat('a',64),'Synthetic evidence only',clock_timestamp()+interval '1 day'))::text,true);
select set_config('test.verification',current_setting('test.verification'),true);
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000111',false);
set role authenticated;
select pg_temp.expect_error($q$select public.clinical_scope_bind(current_setting('test.case')::uuid,'observaciones',null,false,'Synthetic','Synthetic')$q$,'explicit_permission_required');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000110',false);
set role authenticated;
select public.permission_grant(current_setting('test.clinic')::uuid,'00000000-0000-0000-0000-000000000111','clinical.authorize',null,now()+interval '1 day','Synthetic authority');
select public.permission_grant(current_setting('test.clinic')::uuid,'00000000-0000-0000-0000-000000000112','clinical.read',null,now()+interval '1 day','Synthetic clinical read');
select public.permission_grant(current_setting('test.clinic')::uuid,'00000000-0000-0000-0000-000000000112','procedure.perform',current_setting('test.other_procedure')::uuid,now()+interval '1 day','Synthetic wrong type');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000111',false);
set role authenticated;

select public.clinical_scope_bind(current_setting('test.case')::uuid,'evaluacion',current_setting('test.procedure')::uuid,true,'Synthetic anesthesia','Synthetic binding');
select public.clinical_scope_bind(current_setting('test.case')::uuid,'cuidados',current_setting('test.procedure')::uuid,true,'Synthetic anesthesia','Synthetic binding');
select public.clinical_authorize(current_setting('test.case')::uuid,auth.uid(),'evaluacion',to_char(clock_timestamp()+interval '1 day','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),repeat('a',48));
select public.clinical_authorize(current_setting('test.case')::uuid,auth.uid(),'cuidados',to_char(clock_timestamp()+interval '1 day','YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),repeat('9',48));
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000110',true);
set role authenticated;
select public.permission_grant(current_setting('test.clinic')::uuid,'00000000-0000-0000-0000-000000000111','procedure.perform',current_setting('test.procedure')::uuid,now()+interval '1 day','Synthetic anesthesia');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000111',true);
set role authenticated;
do $$declare c uuid=current_setting('test.case')::uuid; e uuid=gen_random_uuid(); a uuid; b uuid; t timestamptz=clock_timestamp(); begin
 a=public.emergency_event_append(c,e,'assessment',t,'{"notes":"initial"}',repeat('b',48));
 b=public.emergency_event_append(c,e,'assessment',t,'{"notes":"initial"}',repeat('b',48));
 perform pg_temp.assert_true(a=b,'retry identity');
 perform pg_temp.expect_error(format('select public.emergency_event_append(%L,%L,%L,%L,%L,%L)',c,e,'intake',t,'{}',repeat('4',48)),'invalid_emergency_payload');
 perform pg_temp.expect_error(format('select public.emergency_event_append(%L,%L,%L,%L,%L,%L)',c,e,'transfusion',t,'{"product_id":"x","product_type":"x","administered_ml":"-1"}',repeat('5',48)),'invalid_emergency_payload');
 perform pg_temp.expect_error(format('select public.emergency_event_append(%L,%L,%L,%L,%L,%L)',c,e,'rcp',t,'{"kind":"unknown"}',repeat('6',48)),'invalid_emergency_payload');
 perform pg_temp.expect_error(format('select public.emergency_event_append(%L,%L,%L,%L,%L,%L,%L,%L)',c,gen_random_uuid(),'assessment',t,'{}',repeat('1',48),a,'Cross episode'),'invalid_correction');
 perform pg_temp.expect_error(format('select public.emergency_event_append(%L,%L,%L,%L,%L,%L)',c,e,'unknown',t,'{}',repeat('2',48)),'invalid_emergency_event');
 perform pg_temp.expect_error(format('select public.emergency_event_append(%L,%L,%L,%L,%L,%L)',c,e,'assessment',t,'[]',repeat('3',48)),'invalid_emergency_event');
 perform public.emergency_event_append(c,e,'assessment',t,'{"notes":"corrected"}',repeat('c',48),a,'Synthetic correction');
 perform pg_temp.assert_true(jsonb_array_length(public.emergency_events_list(c))=2,'history preserved');
 perform pg_temp.assert_true((public.emergency_events_list(c)->0->>'recorded_by')=auth.uid()::text,'server actor');
end$$;
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000113',true);
set role authenticated;
select pg_temp.expect_error($q$select public.emergency_events_list(current_setting('test.case')::uuid)$q$,'clinical_access_denied');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000112',true);
set role authenticated;
select pg_temp.assert_true(jsonb_array_length(public.emergency_events_list(current_setting('test.case')::uuid))=2,'reader access');
select pg_temp.expect_error($q$select public.emergency_event_append(current_setting('test.case')::uuid,gen_random_uuid(),'assessment',clock_timestamp(),'{}',repeat('e',48))$q$,'explicit_procedure_permission_required');
reset role;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000111',true);
set role authenticated;
select public.clinical_authorization_revoke((select id from public.person_procedure_authorizations where case_id=current_setting('test.case')::uuid and scope='cuidados' and person_id=auth.uid()),'Synthetic revocation',repeat('f',48));
select pg_temp.expect_error($q$select public.emergency_event_append(current_setting('test.case')::uuid,gen_random_uuid(),'assessment',clock_timestamp(),'{}',repeat('e',48))$q$,'case_authorization_required');
reset role;
rollback;
