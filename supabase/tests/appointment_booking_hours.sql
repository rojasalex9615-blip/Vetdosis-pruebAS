-- Isolated synthetic fixtures. Never apply this file to a connected project.
create or replace function pg_temp.assert_booking(v boolean,msg text) returns void language plpgsql as $$begin if v is distinct from true then raise exception 'ASSERT booking: %',msg;end if;end$$;
create or replace function pg_temp.booking_error(sql text,expected text) returns void language plpgsql as $$begin
 begin execute sql;exception when others then if position(expected in sqlerrm)>0 then return;end if;raise;end;
 raise exception 'Expected rejection: %',expected;
end$$;
insert into auth.users(id,email,email_confirmed_at) values
 ('10000000-0000-0000-0000-000000000900','booking-admin@example.test',now()),
 ('10000000-0000-0000-0000-000000000901','booking-reader@example.test',now()),
 ('10000000-0000-0000-0000-000000000902','booking-other@example.test',now());
select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000900',false);
select public.create_clinic('Synthetic booking A') as clinic \gset
insert into public.clinic_members(clinic_id,user_id,role) values(:'clinic','10000000-0000-0000-0000-000000000901','recepcion');
select set_config('booking.clinic',:'clinic',false);
select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000902',false);
select public.create_clinic('Synthetic booking B') as other_clinic \gset
select set_config('booking.other_clinic',:'other_clinic',false);
select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000900',false);
set role authenticated;
select public.permission_grant(:'clinic',auth.uid(),'appointment.manage',null,now()+interval '1 day','Synthetic booking manage');
select public.permission_grant(:'clinic',auth.uid(),'appointment.read',null,now()+interval '1 day','Synthetic booking read');
select public.permission_grant(:'clinic',auth.uid(),'workspace.manage',null,now()+interval '1 day','Synthetic booking configuration');
select public.permission_grant(:'clinic','10000000-0000-0000-0000-000000000901','appointment.read',null,now()+interval '1 day','Synthetic second reader') as read_grant \gset
select set_config('booking.read_grant',:'read_grant',false);
select pg_temp.assert_booking(public.appointment_booking_calendar(:'clinic','2030-01-01',auth.uid())->'days'='[]','unconfigured calendar invented availability');
select jsonb_build_object('timezone','America/Mexico_City','week',(select jsonb_object_agg(i::text,'{"open":"09:00","close":"18:00","start":"10:00","end":"17:00"}'::jsonb) from generate_series(1,7) i)) as config \gset
select set_config('booking.config',:'config',false);
select public.appointment_booking_hours_save(:'clinic',:'config',0,repeat('a',48));
select public.appointment_booking_hours_save(:'clinic',:'config',0,repeat('a',48));
select pg_temp.assert_booking(public.appointment_booking_calendar(:'clinic','2030-01-01',auth.uid())->'config'->>'revision'='1','save retry mutated version');
select pg_temp.booking_error($q$select public.appointment_booking_hours_save(current_setting('booking.clinic')::uuid,jsonb_set(current_setting('booking.config')::jsonb,'{week,1,start}','"08:00"'),1,repeat('b',48))$q$,'services_outside_opening_hours');
select public.ops_write(:'clinic','appointment',jsonb_build_object('patient_name','Synthetic duration','species','synthetic','kind','consulta','professional_id',auth.uid(),'starts_at','2030-01-07T10:30:00-06:00','ends_at','2030-01-07T12:30:00-06:00'),repeat('c',48));
select public.ops_write(:'clinic','appointment',jsonb_build_object('patient_name','Synthetic manual','species','synthetic','kind','consulta','professional_id',auth.uid(),'starts_at','2030-01-07T14:00:00-06:00'),repeat('d',48)) as manual_id \gset
select set_config('booking.manual',:'manual_id',false);
reset role;
select pg_temp.assert_booking((select end_is_estimate and ends_at=starts_at+interval '1 hour' and state='agendado' from public.clinic_appointments where id=:'manual_id'),'start-only reservation did not remain manually open');
set role authenticated;
select pg_temp.assert_booking((select d->>'free'='3' and d->>'total'='7' and d->>'booked'='2' from jsonb_array_elements(public.appointment_booking_calendar(:'clinic','2030-01-01',auth.uid())->'days') d where d->>'day'='2030-01-07'),'partial intervals or hourly reservation counted incorrectly');
select pg_temp.assert_booking((select d->>'available_minutes'='240' and d->'free_windows'->0->>'label'='10:00–10:30' from jsonb_array_elements(public.appointment_booking_calendar(:'clinic','2030-01-01',auth.uid())->'days') d where d->>'day'='2030-01-07'),'exact end times lost partial-hour availability');
select pg_temp.booking_error($q$select public.ops_write(current_setting('booking.clinic')::uuid,'appointment',jsonb_build_object('patient_name','Synthetic overlap','species','synthetic','kind','consulta','professional_id',auth.uid(),'starts_at','2030-01-07T14:30:00-06:00'),repeat('e',48))$q$,'appointment_overlap');
select pg_temp.booking_error($q$select public.ops_write(current_setting('booking.clinic')::uuid,'appointment',jsonb_build_object('patient_name','Synthetic outside services','species','synthetic','kind','consulta','professional_id',auth.uid(),'starts_at','2030-01-07T09:00:00-06:00'),repeat('f',48))$q$,'outside_booking_hours');
select public.ops_write(:'clinic','appointment_reschedule',jsonb_build_object('id',:'manual_id','version',1,'reason','Synthetic change','starts_at','2030-01-07T15:00:00-06:00','ends_at','2030-01-07T16:00:00-06:00'),repeat('1',48));
select public.ops_write(:'clinic','appointment',jsonb_build_object('patient_name','Synthetic manual','species','synthetic','kind','consulta','professional_id',auth.uid(),'starts_at','2030-01-07T14:00:00-06:00'),repeat('d',48));
reset role;
select pg_temp.assert_booking((select not end_is_estimate and version=2 and extract(hour from starts_at at time zone 'America/Mexico_City')=15 from public.clinic_appointments where id=:'manual_id'),'old create retry overwrote rescheduled appointment');
select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000901',false);set role authenticated;
select pg_temp.assert_booking(public.appointment_booking_calendar(:'clinic','2030-01-01','10000000-0000-0000-0000-000000000900')->>'can_configure'='false','reader gained configuration');
select pg_temp.booking_error($q$select public.appointment_booking_hours_save(current_setting('booking.clinic')::uuid,current_setting('booking.config')::jsonb,1,repeat('2',48))$q$,'access_denied');
select pg_temp.booking_error($q$select public.appointment_booking_calendar(current_setting('booking.clinic')::uuid,'2030-01-01','10000000-0000-0000-0000-000000000902')$q$,'invalid_professional');
select pg_temp.booking_error($q$select * from private.clinic_appointment_hours$q$,'permission denied');
select pg_temp.booking_error($q$select public.appointment_booking_calendar(current_setting('booking.other_clinic')::uuid,'2030-01-01',null)$q$,'access_denied');
reset role;
select set_config('request.jwt.claim.sub','10000000-0000-0000-0000-000000000902',false);set role authenticated;
select pg_temp.booking_error($q$select public.appointment_booking_calendar(current_setting('booking.clinic')::uuid,'2030-01-01',null)$q$,'access_denied');
reset role;
set role anon;
select pg_temp.booking_error($q$select public.appointment_booking_calendar(null,'2030-01-01',null)$q$,'permission denied');
reset role;
select pg_temp.assert_booking(not has_function_privilege('authenticated','private.permission_appointment_write_before_booking(uuid,text,jsonb,text)','execute'),'legacy booking helper exposed');
select pg_temp.assert_booking((select relrowsecurity from pg_class where oid='private.clinic_appointment_hours'::regclass),'hours RLS absent');
