begin;
create table private.emergency_episodes (
 id uuid primary key,
 clinic_id uuid not null,
 case_id uuid not null,
 unique(clinic_id,case_id,id),
 foreign key(clinic_id,case_id) references public.clinical_cases(clinic_id,id)
);
create table private.emergency_events (
 id uuid primary key default gen_random_uuid(),
 clinic_id uuid not null,
 case_id uuid not null,
 episode_id uuid not null,
 kind text not null check(kind in ('intake','assessment','intervention','reassessment','disposition','rcp','transfusion','toxicology')),
 observed_at timestamptz not null,
 recorded_at timestamptz not null default clock_timestamp(),
 recorded_by uuid not null references auth.users(id),
 payload jsonb not null check(jsonb_typeof(payload)='object'),
 replaces_id uuid unique,
 correction_reason text,
 unique(clinic_id,case_id,episode_id,id),
 foreign key(clinic_id,case_id,episode_id) references private.emergency_episodes(clinic_id,case_id,id),
 foreign key(clinic_id,case_id,episode_id,replaces_id) references private.emergency_events(clinic_id,case_id,episode_id,id),
 check(observed_at<=recorded_at),
 check((replaces_id is null and correction_reason is null) or
 (replaces_id is not null and correction_reason is not null and length(trim(correction_reason)) between 1 and 1000))
);
alter table private.emergency_episodes enable row level security;
alter table private.emergency_events enable row level security;
revoke all on private.emergency_episodes,private.emergency_events from public,anon,authenticated;
create function public.emergency_event_append(p_case uuid,p_episode uuid,p_kind text,p_observed timestamptz,p_payload jsonb,p_operation text,p_replaces uuid default null,p_reason text default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare c public.clinical_cases; saved uuid; fingerprint jsonb; prior_kind text;
begin
 if auth.uid() is null then raise exception 'clinical_access_denied'; end if;
 select * into c from public.clinical_cases where id=p_case;
 if not found then raise exception 'clinical_access_denied'; end if;
 perform 1 from public.clinics where id=c.clinic_id for update;
 select * into c from public.clinical_cases where id=p_case for update;
 if not found then raise exception 'clinical_access_denied'; end if;
 perform private.clinical_write_check(c,'evaluacion',auth.uid(),p_observed);
 perform private.clinical_write_check(c,'cuidados',auth.uid(),p_observed);
 if p_episode is null or p_observed is null or p_observed>clock_timestamp()
 or p_kind is null or p_kind not in ('intake','assessment','intervention','reassessment','disposition','rcp','transfusion','toxicology')
 or jsonb_typeof(p_payload) is distinct from 'object' or octet_length(p_payload::text)>65536
 or p_operation is null or length(p_operation) not between 1 and 200
 then raise exception 'invalid_emergency_event'; end if;
 if p_kind='intake' and (jsonb_typeof(p_payload->'reason') is distinct from 'string' or length(trim(p_payload->>'reason'))=0) then raise exception 'invalid_emergency_payload'; end if;
 if p_kind='transfusion' and (jsonb_typeof(p_payload->'product_id') is distinct from 'string' or length(trim(p_payload->>'product_id'))=0 or jsonb_typeof(p_payload->'product_type') is distinct from 'string' or length(trim(p_payload->>'product_type'))=0) then raise exception 'invalid_emergency_payload'; end if;
 if p_kind='transfusion' and p_payload ? 'administered_ml' then
 if coalesce(p_payload->>'administered_ml','') !~ '^[0-9]+([.][0-9]+)?('kind','emergency_event','case',p_case,'episode',p_episode,'event_kind',p_kind,'observed',p_observed,'payload',p_payload,'replaces',p_replaces,'reason',p_reason);
 saved=private.vet_receipt(c.clinic_id,p_operation,fingerprint);
 if saved is not null then return saved; end if;
 insert into private.emergency_episodes(id,clinic_id,case_id) values(p_episode,c.clinic_id,c.id) on conflict(id) do nothing;
 if not exists(select 1 from private.emergency_episodes where id=p_episode and clinic_id=c.clinic_id and case_id=c.id) then raise exception 'invalid_episode'; end if;
 if p_replaces is not null then
 select kind into prior_kind from private.emergency_events where id=p_replaces and clinic_id=c.clinic_id and case_id=c.id and episode_id=p_episode;
 if not found or prior_kind<>p_kind then raise exception 'invalid_correction'; end if;
 end if;
 insert into private.emergency_events(clinic_id,case_id,episode_id,kind,observed_at,recorded_by,payload,replaces_id,correction_reason)
 values(c.clinic_id,c.id,p_episode,p_kind,p_observed,auth.uid(),p_payload,p_replaces,p_reason) returning id into saved;
 insert into private.vet_operation_receipts values(auth.uid(),c.clinic_id,p_operation,fingerprint,saved);
 insert into public.audit_log(clinic_id,actor_id,action,entity_id,details)
 values(c.clinic_id,auth.uid(),'emergency_event_appended',saved::text,jsonb_build_object('case_id',c.id,'episode_id',p_episode,'kind',p_kind));
 return saved;
end $$;
create function public.emergency_events_list(p_case uuid,p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.clinical_cases;
begin
 if auth.uid() is null then raise exception 'clinical_access_denied'; end if;
 select * into c from public.clinical_cases where id=p_case;
 if not found or private.clinical_readable(c) is not true then raise exception 'clinical_access_denied'; end if;
 return coalesce((select jsonb_agg(to_jsonb(r) order by r.recorded_at desc,r.id) from
 (select * from private.emergency_events where clinic_id=c.clinic_id and case_id=c.id order by recorded_at desc,id limit 50 offset greatest(coalesce(p_offset,0),0)) r),'[]'::jsonb);
end $$;
revoke all on function public.emergency_event_append(uuid,uuid,text,timestamptz,jsonb,text,uuid,text),public.emergency_events_list(uuid,integer) from public,anon,authenticated;
grant execute on function public.emergency_event_append(uuid,uuid,text,timestamptz,jsonb,text,uuid,text),public.emergency_events_list(uuid,integer) to authenticated;
notify pgrst,'reload schema';
commit;
 then raise exception 'invalid_emergency_payload'; end if;
 end if;
 if p_kind='rcp' and coalesce(p_payload->>'kind','') not in ('arrestRecognized','compressionsStarted','compressionsPaused','ventilation','rhythmAssessment','medication','defibrillation','spontaneousCirculation','rearrest','resuscitationEnded','note') then raise exception 'invalid_emergency_payload'; end if;
 fingerprint=jsonb_build_object('kind','emergency_event','case',p_case,'episode',p_episode,'event_kind',p_kind,'observed',p_observed,'payload',p_payload,'replaces',p_replaces,'reason',p_reason);
 saved=private.vet_receipt(c.clinic_id,p_operation,fingerprint);
 if saved is not null then return saved; end if;
 insert into private.emergency_episodes(id,clinic_id,case_id) values(p_episode,c.clinic_id,c.id) on conflict(id) do nothing;
 if not exists(select 1 from private.emergency_episodes where id=p_episode and clinic_id=c.clinic_id and case_id=c.id) then raise exception 'invalid_episode'; end if;
 if p_replaces is not null then
 select kind into prior_kind from private.emergency_events where id=p_replaces and clinic_id=c.clinic_id and case_id=c.id and episode_id=p_episode;
 if not found or prior_kind<>p_kind then raise exception 'invalid_correction'; end if;
 end if;
 insert into private.emergency_events(clinic_id,case_id,episode_id,kind,observed_at,recorded_by,payload,replaces_id,correction_reason)
 values(c.clinic_id,c.id,p_episode,p_kind,p_observed,auth.uid(),p_payload,p_replaces,p_reason) returning id into saved;
 insert into private.vet_operation_receipts values(auth.uid(),c.clinic_id,p_operation,fingerprint,saved);
 insert into public.audit_log(clinic_id,actor_id,action,entity_id,details)
 values(c.clinic_id,auth.uid(),'emergency_event_appended',saved::text,jsonb_build_object('case_id',c.id,'episode_id',p_episode,'kind',p_kind));
 return saved;
end $$;
create function public.emergency_events_list(p_case uuid,p_offset integer default 0)
returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.clinical_cases;
begin
 if auth.uid() is null then raise exception 'clinical_access_denied'; end if;
 select * into c from public.clinical_cases where id=p_case;
 if not found or private.clinical_readable(c) is not true then raise exception 'clinical_access_denied'; end if;
 return coalesce((select jsonb_agg(to_jsonb(r) order by r.recorded_at desc,r.id) from
 (select * from private.emergency_events where clinic_id=c.clinic_id and case_id=c.id order by recorded_at desc,id limit 50 offset greatest(coalesce(p_offset,0),0)) r),'[]'::jsonb);
end $$;
revoke all on function public.emergency_event_append(uuid,uuid,text,timestamptz,jsonb,text,uuid,text),public.emergency_events_list(uuid,integer) from public,anon,authenticated;
grant execute on function public.emergency_event_append(uuid,uuid,text,timestamptz,jsonb,text,uuid,text),public.emergency_events_list(uuid,integer) to authenticated;
notify pgrst,'reload schema';
commit;
