-- Pruebas candidate: shared opening hours and optional planned appointment end.
-- No hours, memberships, grants or clinical records are seeded.
begin;
alter table public.clinic_appointments add column end_is_estimate boolean not null default false;
comment on column public.clinic_appointments.end_is_estimate is 'True: no planned end was supplied; ends_at reserves one hour for booking only. Never actual completion.';
create table private.clinic_appointment_hours(
 clinic_id uuid primary key references public.clinics(id),
 timezone text not null,
 week jsonb not null check(jsonb_typeof(week)='object'),
 revision integer not null default 1 check(revision>0),
 updated_by uuid not null references auth.users(id),
 updated_at timestamptz not null default clock_timestamp()
);
alter table private.clinic_appointment_hours enable row level security;
revoke all on private.clinic_appointment_hours from public,anon,authenticated;
create trigger beta_write_guard before insert or update or delete on private.clinic_appointment_hours
for each row execute function private.beta_write_guard();
create index if not exists clinic_appointments_booking_active on public.clinic_appointments(clinic_id,professional_id,starts_at,ends_at)
where state not in ('cancelado','entregado');

create function private.booking_hours_json(p_clinic uuid) returns jsonb language sql stable set search_path='' as $$
 select coalesce((select jsonb_build_object('timezone',timezone,'week',week,'revision',revision) from private.clinic_appointment_hours where clinic_id=p_clinic),jsonb_build_object('timezone',null,'week','{}'::jsonb,'revision',0));
$$;
revoke all on function private.booking_hours_json(uuid) from public,anon,authenticated;

create function public.appointment_booking_hours_save(p_clinic uuid,p_config jsonb,p_revision integer,p_operation text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare pair record;entry jsonb;tz text;grant_id uuid;fp jsonb;prior uuid;version integer;
begin
 if auth.uid() is null then raise exception 'authentication_required';end if;
 if not private.beta_read_allowed() then raise exception 'beta_access_denied';end if;
 perform 1 from public.clinics where id=p_clinic for update;
 perform 1 from public.clinic_members where clinic_id=p_clinic and user_id=auth.uid() and role='admin' for share;
 if not found then raise exception 'access_denied';end if;
 grant_id=private.permission_require(p_clinic,'workspace.manage');
 if not exists(select 1 from private.member_permission_grants where id=grant_id and valid_until>clock_timestamp()) then raise exception 'explicit_permission_required';end if;
 if jsonb_typeof(p_config) is distinct from 'object' or octet_length(p_config::text)>5000 or jsonb_typeof(p_config->'week') is distinct from 'object' then raise exception 'invalid_booking_hours';end if;
 tz=p_config->>'timezone';
 if not exists(select 1 from pg_catalog.pg_timezone_names where name=tz) then raise exception 'invalid_timezone';end if;
 for pair in select * from jsonb_each(p_config->'week') loop
  entry=pair.value;
  if pair.key !~ '^[1-7]$' or jsonb_typeof(entry) is distinct from 'object'
   or coalesce(entry->>'start','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
   or coalesce(entry->>'end','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
   or coalesce(entry->>'open','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
   or coalesce(entry->>'close','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
   then raise exception 'invalid_booking_hours';end if;
  if (entry->>'open')::time>(entry->>'start')::time or (entry->>'end')::time>(entry->>'close')::time then raise exception 'services_outside_opening_hours';end if;
  if (entry->>'end')::time - (entry->>'start')::time < interval '1 hour' then raise exception 'booking_hours_minimum_hour';end if;
 end loop;
 fp=jsonb_build_object('kind','appointment_hours','config',p_config,'revision',p_revision);
 prior=private.vet_receipt(p_clinic,p_operation,fp);
 if prior is not null then return private.booking_hours_json(p_clinic);end if;
 select revision into version from private.clinic_appointment_hours where clinic_id=p_clinic;
 if coalesce(version,0) is distinct from p_revision then raise exception 'version_conflict';end if;
 insert into private.clinic_appointment_hours(clinic_id,timezone,week,updated_by)
 values(p_clinic,tz,p_config->'week',auth.uid()) on conflict(clinic_id) do update
 set timezone=excluded.timezone,week=excluded.week,updated_by=auth.uid(),updated_at=clock_timestamp(),revision=private.clinic_appointment_hours.revision+1;
 insert into public.audit_log(clinic_id,actor_id,action,entity_id,details)
 values(p_clinic,auth.uid(),'appointment_hours_saved',p_clinic::text,jsonb_build_object('previous_revision',coalesce(version,0),'permission_grant_id',grant_id));
 insert into private.vet_operation_receipts values(auth.uid(),p_clinic,p_operation,fp,p_clinic);
 return private.booking_hours_json(p_clinic);
end$$;
revoke all on function public.appointment_booking_hours_save(uuid,jsonb,integer,text) from public,anon;
grant execute on function public.appointment_booking_hours_save(uuid,jsonb,integer,text) to authenticated;

create function public.appointment_booking_calendar(p_clinic uuid,p_month date,p_professional uuid default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare cfg private.clinic_appointment_hours;can_read boolean;can_manage boolean;days jsonb='[]';
begin
 if auth.uid() is null or not exists(select 1 from public.clinic_members where clinic_id=p_clinic and user_id=auth.uid()) then raise exception 'access_denied';end if;
 if not private.beta_read_allowed() then raise exception 'beta_access_denied';end if;
 can_read=private.ops_permission_active(p_clinic,'appointment.read');
 can_manage=private.has_clinic_role(p_clinic,array['admin']) and private.ops_permission_active(p_clinic,'workspace.manage');
 if not can_read and not can_manage and not private.ops_permission_active(p_clinic,'appointment.manage') then raise exception 'explicit_permission_required';end if;
 if p_month is null or p_month<current_date-interval '1 year' or p_month>current_date+interval '6 years' then raise exception 'invalid_booking_month';end if;
 if p_professional is not null and not exists(select 1 from public.clinic_members where clinic_id=p_clinic and user_id=p_professional) then raise exception 'invalid_professional';end if;
 select * into cfg from private.clinic_appointment_hours where clinic_id=p_clinic;
 if cfg.clinic_id is not null and p_professional is not null and can_read then
  with dates as (
   select d::date booking_day from generate_series(date_trunc('month',p_month::timestamp),date_trunc('month',p_month::timestamp)+interval '1 month'-interval '1 day',interval '1 day') d
  ), hours as (
   select booking_day,cfg.week->extract(isodow from booking_day)::int::text h from dates
  ), periods as (
   select booking_day,(booking_day+(h->>'start')::time) at time zone cfg.timezone start_at,
    (booking_day+(h->>'end')::time) at time zone cfg.timezone end_at from hours where h is not null
  ), slots as (
   select booking_day,s start_at,s+interval '1 hour' end_at from periods
   cross join lateral generate_series(start_at,end_at-interval '1 hour',interval '1 hour') s
  ), free_segments as (
   select p.booking_day,unnest(tstzmultirange(tstzrange(greatest(p.start_at,now()),p.end_at,'[)')) -
    coalesce((select range_agg(tstzrange(greatest(a.starts_at,p.start_at,now()),least(a.ends_at,p.end_at),'[)'))
      from public.clinic_appointments a where a.clinic_id=p_clinic and a.professional_id=p_professional
      and a.state not in ('cancelado','entregado') and a.starts_at<p.end_at and a.ends_at>greatest(p.start_at,now())), '{}'::tstzmultirange)) gap
   from periods p where p.end_at>now()
  ), status as (
   select booking_day,start_at,end_at,not exists(select 1 from public.clinic_appointments a
    where a.clinic_id=p_clinic and a.professional_id=p_professional and a.state not in ('cancelado','entregado')
    and a.starts_at<end_at and a.ends_at>start_at) available
   from slots where start_at>=now()
  ), totals as (
   select d.booking_day,count(s.start_at)::int total,count(s.start_at) filter(where s.available)::int free,
    coalesce(jsonb_agg(jsonb_build_object('start',s.start_at,'end',s.end_at,'free',s.available,'label',to_char(s.start_at at time zone cfg.timezone,'HH24:MI')) order by s.start_at) filter(where s.start_at is not null),'[]') slots
   from dates d left join status s using(booking_day) group by d.booking_day
  ) select jsonb_agg(jsonb_build_object('day',booking_day,'total',total,'free',free,'slots',slots,
    'available_minutes',coalesce((select sum(extract(epoch from (upper(f.gap)-lower(f.gap)))/60)::int from free_segments f where f.booking_day=totals.booking_day),0),
    'maximum_free_minutes',coalesce((select max(extract(epoch from (upper(f.gap)-lower(f.gap)))/60)::int from free_segments f where f.booking_day=totals.booking_day),0),
    'free_windows',coalesce((select jsonb_agg(jsonb_build_object('start',lower(f.gap),'end',upper(f.gap),
      'label',to_char(lower(f.gap) at time zone cfg.timezone,'HH24:MI')||'–'||to_char(upper(f.gap) at time zone cfg.timezone,'HH24:MI')) order by lower(f.gap)) from free_segments f where f.booking_day=totals.booking_day),'[]'::jsonb),
    'booked', (select count(*) from public.clinic_appointments a where a.clinic_id=p_clinic and a.professional_id=p_professional and a.state not in ('cancelado','entregado') and (a.starts_at at time zone cfg.timezone)::date=booking_day)) order by booking_day) into days from totals;
 end if;
 return jsonb_build_object('schema_version',1,'clinic_id',p_clinic,'professional_id',p_professional,
  'month',date_trunc('month',p_month::timestamp)::date,'can_configure',can_manage,'can_read',can_read,
  'today',case when cfg.timezone is null then current_date else (now() at time zone cfg.timezone)::date end,'config',private.booking_hours_json(p_clinic),'days',coalesce(days,'[]'),'generated_at',now());
end$$;
revoke all on function public.appointment_booking_calendar(uuid,date,uuid) from public,anon;
grant execute on function public.appointment_booking_calendar(uuid,date,uuid) to authenticated;

-- Keep existing locks, grants, overlap validation, receipts, audit and transitions.
-- Only translate a missing PLANNED end to a one-hour booking reservation.
alter function private.permission_appointment_write(uuid,text,jsonb,text) rename to permission_appointment_write_before_booking;
revoke all on function private.permission_appointment_write_before_booking(uuid,text,jsonb,text) from public,anon,authenticated;
create function private.permission_appointment_write(p_clinic uuid,p_action text,p_data jsonb,p_operation text)
returns uuid language plpgsql security definer set search_path='' as $$
declare data jsonb=p_data;v_id uuid;estimated boolean;fp jsonb;already_saved boolean;
 grant_id uuid;cfg private.clinic_appointment_hours;start_at timestamptz;end_at timestamptz;local_day date;h jsonb;
begin
 if p_action is null or p_action not in ('appointment','appointment_reschedule') then return private.permission_appointment_write_before_booking(p_clinic,p_action,p_data,p_operation);end if;
 if auth.uid() is null then raise exception 'authentication_required';end if;
 perform 1 from public.clinics where id=p_clinic for update;
 perform 1 from public.clinic_members where clinic_id=p_clinic and user_id=auth.uid() for share;
 if not found then raise exception 'access_denied';end if;
 grant_id=private.permission_require(p_clinic,'appointment.manage');
 if not exists(select 1 from private.member_permission_grants where id=grant_id and valid_until>clock_timestamp()) then raise exception 'explicit_permission_required';end if;
 if jsonb_typeof(p_data) is distinct from 'object' then raise exception 'invalid_data';end if;
 start_at=(p_data->>'starts_at')::timestamptz;
 estimated=nullif(btrim(p_data->>'ends_at'),'') is null;
 end_at=case when estimated then start_at+interval '1 hour' else (p_data->>'ends_at')::timestamptz end;
 if start_at is null or end_at<=start_at or end_at>start_at+interval '24 hours' then raise exception 'invalid_appointment_time';end if;
 if estimated then data=jsonb_set(jsonb_set(data,'{ends_at}',to_jsonb(end_at)),'{end_is_estimate}','true'::jsonb);end if;
 already_saved=exists(select 1 from private.vet_operation_receipts where user_id=auth.uid() and clinic_id=p_clinic and operation_id=p_operation);
 -- Check changed hours only on new operations; authorized exact retries remain valid.
 if not already_saved then
  select * into cfg from private.clinic_appointment_hours where clinic_id=p_clinic;
  if cfg.clinic_id is not null then
   local_day=(start_at at time zone cfg.timezone)::date;
   h=cfg.week->extract(isodow from local_day)::int::text;
   if h is null or start_at<(local_day+(h->>'start')::time) at time zone cfg.timezone
    or end_at>(local_day+(h->>'end')::time) at time zone cfg.timezone then raise exception 'outside_booking_hours';end if;
  end if;
 end if;
 v_id=private.permission_appointment_write_before_booking(p_clinic,p_action,data,p_operation);
 if not already_saved then
  update public.clinic_appointments set end_is_estimate=estimated where clinic_id=p_clinic and id=v_id;
  insert into public.audit_log(clinic_id,actor_id,action,entity_id,details)
  values(p_clinic,auth.uid(),'appointment_planned_end',v_id::text,jsonb_build_object('end_is_estimate',estimated));
 end if;
 return v_id;
end$$;
revoke all on function private.permission_appointment_write(uuid,text,jsonb,text) from public,anon,authenticated;

alter function private.clinic_snapshot(uuid) rename to clinic_snapshot_before_booking;
revoke all on function private.clinic_snapshot_before_booking(uuid) from public,anon,authenticated;
create function private.clinic_snapshot(p_clinic uuid) returns text language plpgsql security definer set search_path='' as $$
declare snapshot jsonb;begin
 snapshot=private.clinic_snapshot_before_booking(p_clinic)::jsonb;
 return jsonb_set(snapshot,array['tables','clinic_appointment_hours'],coalesce((select jsonb_agg(to_jsonb(h)) from private.clinic_appointment_hours h where clinic_id=p_clinic),'[]'::jsonb),true)::text;
end$$;
revoke all on function private.clinic_snapshot(uuid) from public,anon,authenticated;
-- Extend only the existing authorized appointment projection; keep its masking.
do $$declare f record;begin
 for f in select p.oid from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.proname like 'ops_dashboard%' and p.prosrc like '%90 days%'
 loop execute replace(pg_get_functiondef(f.oid), 'interval ''90 days''', 'interval ''6 months''');end loop;
end$$;
notify pgrst,'reload schema';
commit;
