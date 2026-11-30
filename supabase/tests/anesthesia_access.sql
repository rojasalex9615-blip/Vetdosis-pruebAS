-- Run after candidate schema in a test database.
begin;
do $$begin
 if has_table_privilege('authenticated','private.anesthesia_records','SELECT') or has_table_privilege('authenticated','private.anesthesia_records','INSERT') then raise exception 'direct access exposed'; end if;
 if has_function_privilege('anon','public.anesthesia_records_list(uuid,integer)','EXECUTE') or has_function_privilege('anon','public.anesthesia_record_save(uuid,uuid,integer,jsonb,text)','EXECUTE') then raise exception 'anonymous execution exposed'; end if;
end$$;
set local role authenticated;
select set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000000',true);
do $$begin
 begin perform public.anesthesia_records_list('00000000-0000-0000-0000-000000000000'); raise exception 'unexpected read'; exception when raise_exception then if sqlerrm <> 'clinical_access_denied' then raise; end if; end;
 begin perform public.anesthesia_record_save('00000000-0000-0000-0000-000000000000',null,0,'{"schema_version":1,"fields":{},"readings":[]}',repeat('a',48)); raise exception 'unexpected write'; exception when raise_exception then if sqlerrm <> 'clinical_access_denied' then raise; end if; end;
end$$;
reset role;

rollback;
