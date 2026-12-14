-- Disposable database only. Never run as a production migration.
set role authenticated;
    do $$
    declare c uuid := '00000000-0000-0000-0000-000000000011'; p uuid := '00000000-0000-0000-0000-000000000021'; r jsonb;
    begin
      assert not has_function_privilege('anon','public.vet_patient_identification(uuid,uuid,jsonb,bigint)','execute');
      assert not has_table_privilege('authenticated','private.vet_patient_identification','select');
      assert public.vet_patient_identification(c,p) = '{"version":0,"fields":{}}';
      assert public.vet_patient_identification(c,p,'{}',0) = '{"version":0,"fields":{}}';
      r := public.vet_patient_identification(c,p,'{"microchip":" 00123 ","coat_color":"  "}',0);
      assert r = '{"version":1,"fields":{"microchip":"00123"}}';
      assert public.vet_patient_identification(c,p,'{"microchip":"00123"}',0) = r;
      begin
        perform public.vet_patient_identification(c,p,'{"coat_color":"café"}',0);
        raise exception 'expected stale-write conflict';
      exception when raise_exception then assert sqlerrm='patient_identification_conflict',sqlerrm; end;
      begin
        perform public.vet_patient_identification(c,p,'{"owner_email":"invalid.test"}',1);
        raise exception 'expected unknown-field rejection';
      exception when raise_exception then assert sqlerrm='invalid_patient_identification',sqlerrm; end;
      begin
        perform public.vet_patient_identification('00000000-0000-0000-0000-000000000031',p);
        raise exception 'expected clinic rejection';
      exception when raise_exception then assert sqlerrm='patient_identification_denied',sqlerrm; end;
      assert public.vet_patient_identification(c,p,'{}',1) = '{"version":2,"fields":{}}';
    end $$;
    reset role;
    do $$
    begin
      assert (select count(*) from audit_log)=2;
      assert (select count(*) from vet_patients)=1;
    end $$;
