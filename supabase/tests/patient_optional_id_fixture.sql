-- Disposable database only. Never run as a production migration.
create role anon; create role authenticated; create schema auth; create schema private; grant usage on schema private to authenticated;
    create function auth.uid() returns uuid language sql
    as $$ select '00000000-0000-0000-0000-000000000001'::uuid $$;
    create table clinics(id uuid primary key);
    create table vet_patients(id uuid primary key,clinic_id uuid not null);
    create table audit_log(clinic_id uuid, actor_id uuid,action text,entity_id text);
    create table private.member_permission_grants(id uuid primary key, valid_until timestamptz);
    create function private.permission_effective(c uuid,a uuid,x text) returns uuid language sql
    as $$ select case when c='00000000-0000-0000-0000-000000000011'::uuid then '00000000-0000-0000-0000-000000000041'::uuid end $$;
    create function private.permission_require(c uuid,x text) returns uuid language sql
    as $$ select private.permission_effective(c,auth.uid(),x) $$;
    create function public.beta_access_check(boolean,uuid) returns jsonb language sql as $$ select '{}'::jsonb $$;
    insert into clinics values ('00000000-0000-0000-0000-000000000011'),('00000000-0000-0000-0000-000000000031');
    insert into vet_patients values ('00000000-0000-0000-0000-000000000021','00000000-0000-0000-0000-000000000011');
    insert into private.member_permission_grants values
      ('00000000-0000-0000-0000-000000000041',now()+interval '1 hour');
