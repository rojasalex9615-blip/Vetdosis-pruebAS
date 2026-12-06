-- Prueba local del RPC de instantánea. No ejecutar contra Supabase.
--
--   createdb catalog_snapshot_test
--   psql -v ON_ERROR_STOP=1 -d catalog_snapshot_test \
--     -f supabase/tests/18A_catalog_snapshot_rpc_test.sql

do $$
begin
  if current_database() <> 'catalog_snapshot_test' then
    raise exception
      'Este archivo borra auth/private/vetdosis_reference_staging; ejecútalo solo en la base efímera catalog_snapshot_test.';
  end if;
end $$;

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then
    execute 'create role anon nologin';
  end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    execute 'create role authenticated nologin';
  end if;
end $$;

drop schema if exists auth cascade;
drop schema if exists private cascade;
drop schema if exists vetdosis_reference_staging cascade;

create schema auth;
create schema private;
create schema vetdosis_reference_staging;

create function auth.uid() returns uuid
language sql stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

create table private.test_role(allowed boolean not null);
insert into private.test_role values (true);

create function private.has_clinic_role(target uuid, allowed text[]) returns boolean
language sql stable
as $$
  select coalesce((select allowed from private.test_role limit 1), false)
$$;

create table private.test_permission(grant_id uuid);
insert into private.test_permission values ('33333333-3333-3333-3333-333333333333');

create function private.permission_effective(
  p_clinic uuid,
  p_user uuid,
  p_code text,
  p_procedure uuid default null
) returns uuid
language sql stable
as $$
  select grant_id from private.test_permission limit 1
$$;

create table vetdosis_reference_staging.raw_intake_rows(
  row_key text not null,
  source_filename text not null,
  source_row integer,
  row_sha256 text,
  original_payload jsonb not null
);

create table private.catalog_review_global_status(
  source_catalog text not null,
  source_key text not null,
  catalog_version text,
  status text not null
);

\ir ../proposed/18A_catalog_snapshot_rpc.sql

insert into vetdosis_reference_staging.raw_intake_rows
  (row_key, source_filename, source_row, row_sha256, original_payload)
values
  (
    'ok-1',
    'Pautas_VetDosis_MAESTRO.csv',
    1,
    'sha-ok',
    jsonb_build_object(
      'id_pauta', 'OK-1',
      'nombre_comercial', 'Producto OK',
      'fabricante', 'Laboratorio OK',
      'url_plm', 'https://www.diccionarioveterinarioplm.com/ok',
      'presentacion_exacta', 'Frasco 10 mL',
      'registro_sanitario', 'Q-0000-000',
      'principio_activo', 'Principio',
      'cantidad_pa', '10',
      'unidad_pa', 'mg',
      'base_pa', 'por mL',
      'especie', 'Bovinos',
      'categoria_etapa', 'no especificado',
      'indicacion', 'Indicación',
      'restricciones_edad_peso', 'no especificado',
      'posologia_literal', '1 mL por kg de peso vivo',
      'via', 'Intramuscular',
      'cantidad_admin', '1',
      'unidad_admin', 'mL',
      'referencia', 'por kg de peso vivo',
      'tipo_regla', 'proporcional al peso',
      'intervalo', 'cada 24 h',
      'duracion', '3 días',
      'num_aplicaciones', '3',
      'condiciones_repetir', 'no especificado',
      'maximo_dosis_sitio', 'no especificado',
      'bandas_peso', 'no aplica',
      'fraccionar_tabletas', 'no aplica',
      'contraindicaciones', 'ninguna',
      'tiempo_retiro', 'no aplica',
      'url_evidencia', 'https://www.diccionarioveterinarioplm.com/ok',
      'seccion_pdf', 'DOSIS',
      'fecha_consulta', '2026-11-01',
      'discrepancias', 'ninguna',
      'estado_pauta', 'Pauta documentada',
      'notas', 'Nota'
    )
  ),
  (
    'pending-1',
    'Pautas_VetDosis_MAESTRO.csv',
    2,
    'sha-pending',
    jsonb_build_object('nombre_comercial', 'Producto pendiente')
  );

insert into private.catalog_review_global_status
  (source_catalog, source_key, catalog_version, status)
values
  ('grok_pautas', 'grok_pautas:ok-1', 'pautas_grok_1197_20261115', 'validado'),
  ('grok_pautas', 'grok_pautas:pending-1', 'pautas_grok_1197_20261115', 'pendiente');

do $$
declare
  v_snapshot jsonb;
  v_items jsonb;
  v_hash text;
begin
  perform set_config(
    'request.jwt.claim.sub',
    '11111111-1111-1111-1111-111111111111',
    false
  );

  v_snapshot := public.catalog_snapshot(
    '22222222-2222-2222-2222-222222222222',
    null
  );

  if v_snapshot->>'schema_version' <> 'catalog_snapshot.v1' then
    raise exception 'schema_version inesperado: %', v_snapshot->>'schema_version';
  end if;

  v_items := (v_snapshot->>'pautas_json')::jsonb;
  if jsonb_array_length(v_items) <> 1 then
    raise exception 'se esperaba 1 pauta validada, llegaron %',
      jsonb_array_length(v_items);
  end if;
  if v_items->0->>'id' <> 'OK-1' then
    raise exception 'id inesperado: %', v_items->0->>'id';
  end if;
  if v_items->0->>'review_status' <> 'validado' then
    raise exception 'estado inesperado: %', v_items->0->>'review_status';
  end if;
  if v_items->0->>'source' <> 'remote' then
    raise exception 'source inesperado: %', v_items->0->>'source';
  end if;
  if v_items->0->>'product_name' <> 'Producto OK' then
    raise exception 'product_name inesperado: %', v_items->0->>'product_name';
  end if;
  if v_items->0->>'dose_amount' <> '1'
     or v_items->0->>'dose_unit' <> 'mL'
     or v_items->0->>'dose_reference' <> 'por kg de peso vivo' then
    raise exception 'dosis mal mapeada: %', v_items->0;
  end if;
  if v_items->0->>'rule' <> 'proporcional al peso' then
    raise exception 'regla inesperada: %', v_items->0->>'rule';
  end if;
  if v_items->0->>'literal' <> '1 mL por kg de peso vivo' then
    raise exception 'literal inesperado: %', v_items->0->>'literal';
  end if;
  if v_items->0->>'species' <> 'Bovinos'
     or v_items->0->>'state' <> 'Pauta documentada' then
    raise exception 'especie/estado mal mapeados: %', v_items->0;
  end if;
  if not jsonb_exists(v_items->0, 'product_url')
     or not jsonb_exists(v_items->0, 'evidence_url')
     or not jsonb_exists(v_items->0, 'contraindications') then
    raise exception 'faltan campos del esquema del activo: %', v_items->0;
  end if;

  v_hash := encode(sha256(convert_to(v_snapshot->>'pautas_json', 'UTF8')), 'hex');
  if v_hash <> v_snapshot->>'sha256' then
    raise exception 'sha256 no coincide';
  end if;

  v_snapshot := public.catalog_snapshot(
    '22222222-2222-2222-2222-222222222222',
    v_hash
  );
  if coalesce((v_snapshot->>'unchanged')::boolean, false) is not true then
    raise exception 'se esperaba unchanged=true';
  end if;
end $$;

-- La representación canónica de jsonb::text es la misma que el cliente Dart
-- hashea. El test de Dart usa esta cadena y este hash.
do $$
declare
  v_json text;
  v_hash text;
begin
  v_json := jsonb_build_array(
    jsonb_build_object('z', 1, 'a', jsonb_build_object('b', 2, 'a', 1))
  )::text;
  if v_json <> '[{"a": {"a": 1, "b": 2}, "z": 1}]' then
    raise exception 'json canónico inesperado: %', v_json;
  end if;
  v_hash := encode(sha256(convert_to(v_json, 'UTF8')), 'hex');
  if v_hash <> 'cb415421a71695058be190465753d29e3f889409609e0c228bc9d2e7e254a831' then
    raise exception 'sha256 canónico inesperado: %', v_hash;
  end if;
end $$;

-- Un vacío autorizado no es un error: la instantánea debe poder vaciarse.
do $$
declare
  v_snapshot jsonb;
  v_hash text;
begin
  update private.catalog_review_global_status
     set status = 'pendiente'
   where source_key = 'grok_pautas:ok-1';

  v_snapshot := public.catalog_snapshot(
    '22222222-2222-2222-2222-222222222222',
    null
  );
  if v_snapshot->>'pautas_json' <> '[]' then
    raise exception 'se esperaba pautas_json vacío: %', v_snapshot->>'pautas_json';
  end if;
  v_hash := encode(sha256(convert_to(v_snapshot->>'pautas_json', 'UTF8')), 'hex');
  if v_hash <> '4f53cda18c2baa0c0354bb5f9a3ecbe5ed12ab4d8e11ba873c2f11161202b945' then
    raise exception 'sha256 vacío inesperado: %', v_hash;
  end if;

  update private.catalog_review_global_status
     set status = 'validado'
   where source_key = 'grok_pautas:ok-1';
end $$;

do $$
begin
  update private.test_role set allowed = false;
  begin
    perform public.catalog_snapshot(
      '22222222-2222-2222-2222-222222222222',
      null
    );
    raise exception 'se esperaba denegación por rol';
  exception when sqlstate '42501' then
    null;
  end;

  update private.test_role set allowed = true;
  perform set_config('request.jwt.claim.sub', '', false);
  begin
    perform public.catalog_snapshot(
      '22222222-2222-2222-2222-222222222222',
      null
    );
    raise exception 'se esperaba denegación por auth.uid()';
  exception when sqlstate '42501' then
    null;
  end;
end $$;

\echo catalog_snapshot_rpc_test: OK
