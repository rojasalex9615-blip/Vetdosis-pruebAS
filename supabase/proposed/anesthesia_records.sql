-- Candidate only. Test against the deployed clinical contract before activation.
begin;
create table private.anesthesia_records (
 id uuid primary key default gen_random_uuid(),
 clinic_id uuid not null,
 case_id uuid not null,
 procedure_id uuid not null,
 revision integer not null check (revision > 0),
 payload jsonb not null check (jsonb_typeof(payload) = 'object'),
 recorded_by uuid not null references auth.users(id),
 recorded_at timestamptz not null default clock_timestamp(),
 foreign key (clinic_id,case_id) references public.clinical_cases(clinic_id,id),
 unique (case_id,procedure_id,revision)
);
alter table private.anesthesia_records enable row level security;
revoke all on private.anesthesia_records from public,anon,authenticated;

create function public.anesthesia_record_save(p_case uuid,p_procedure uuid,p_revision integer,p_payload jsonb,p_operation text)
returns uuid language plpgsql security definer set search_path='' as $$
declare c public.clinical_cases; saved_id uuid; fingerprint jsonb; latest integer; procedure_key uuid;
begin
 if auth.uid() is null then raise exception 'clinical_access_denied'; end if;
 select * into c from public.clinical_cases where id=p_case;
 if not found then raise exception 'clinical_access_denied'; end if;
 perform 1 from public.clinics where id=c.clinic_id for update;
 select * into c from public.clinical_cases where id=p_case for update;
 if not found then raise exception 'clinical_access_denied'; end if;
 perform private.clinical_write_check(c,'anestesia',auth.uid(),clock_timestamp());
 if p_payload is null or jsonb_typeof(p_payload) is distinct from 'object'
 or p_payload->>'schema_version' is distinct from '1'
 or jsonb_typeof(p_payload->'fields') is distinct from 'object'
 or jsonb_typeof(p_payload->'readings') is distinct from 'array'
 or octet_length(p_payload::text)>1000000
 or p_revision is null or p_revision<0
 or p_operation is null or length(p_operation) not between 1 and 200
 then raise exception 'invalid_anesthesia_record'; end if;
 fingerprint=jsonb_build_object('kind','anesthesia_record','case',p_case,'procedure',p_procedure,'revision',p_revision,'payload',p_payload);
 saved_id=private.vet_receipt(c.clinic_id,p_operation,fingerprint);
 if saved_id is not null then return saved_id; end if;
 procedure_key=coalesce(p_procedure,gen_random_uuid());
 select coalesce(max(revision),0) into latest from private.anesthesia_records where case_id=c.id and procedure_id=procedure_key;
 if latest<>p_revision or (p_procedure is not null and latest=0) then raise exception 'anesthesia_revision_conflict'; end if;
 insert into private.anesthesia_records(clinic_id,case_id,procedure_id,revision,payload,recorded_by)
 values(c.clinic_id,c.id,procedure_key,latest+1,p_payload,auth.uid()) returning id into saved_id;
 insert into private.vet_operation_receipts values(auth.uid(),c.clinic_id,p_operation,fingerprint,saved_id);
 insert into public.audit_log(clinic_id,actor_id,action,entity_id,details)
 values(c.clinic_id,auth.uid(),'anesthesia_record_saved',saved_id::text,jsonb_build_object('case_id',c.id,'procedure_id',procedure_key,'revision',latest+1));
 return saved_id;
end $$;

create function public.anesthesia_records_list(p_case uuid,p_offset integer default 0)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare c public.clinical_cases;
begin
 if auth.uid() is null then raise exception 'clinical_access_denied'; end if;
 select * into c from public.clinical_cases where id=p_case;
 if not found or private.clinical_readable(c) is not true then raise exception 'clinical_access_denied'; end if;
 return coalesce((select jsonb_agg(to_jsonb(r) order by r.recorded_at desc,r.id) from
 (select * from private.anesthesia_records where case_id=c.id and clinic_id=c.clinic_id order by recorded_at desc,id limit 20 offset greatest(coalesce(p_offset,0),0)) r),'[]'::jsonb);
end $$;
revoke all on function public.anesthesia_record_save(uuid,uuid,integer,jsonb,text),public.anesthesia_records_list(uuid,integer) from public,anon,authenticated;
grant execute on function public.anesthesia_record_save(uuid,uuid,integer,jsonb,text),public.anesthesia_records_list(uuid,integer) to authenticated;
notify pgrst,'reload schema';
commit;
