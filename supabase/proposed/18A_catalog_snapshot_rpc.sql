-- Propuesta aislada. No aplicar en Supabase todavía.
--
-- Instantánea de catálogo para el repositorio offline de la app:
--   * Solo devuelve filas con revisión global "validado".
--   * Exige membresía de clínica y permiso clínico efectivo.
--   * No expone esquemas privados ni datos de pacientes.
--   * El cliente guarda `sha256` y lo envía como `p_known_hash` para evitar
--     descargar la instantánea completa cuando no cambió.

create or replace function public.catalog_snapshot(
  p_clinic uuid,
  p_known_hash text default null
) returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_version text;
  v_payload jsonb;
  v_json text;
  v_hash text;
begin
  if auth.uid() is null
     or not private.has_clinic_role(p_clinic, array['admin', 'mvz', 'revisor'])
     or private.permission_effective(p_clinic, auth.uid(), 'clinical.read') is null
  then
    raise exception 'catalog_snapshot_access_denied' using errcode = '42501';
  end if;

  select coalesce(max(gs.catalog_version), 'pautas_grok_1197_20261115')
  into v_version
  from private.catalog_review_global_status gs
  where gs.source_catalog = 'grok_pautas'
    and gs.status = 'validado';

  -- Mismo esquema que assets/clinical/manufacturer_pautas.v1.json para que
  -- ManufacturerPauta.read lo consuma sin un mapeo distinto en el cliente.
  -- El estado se fija en 'validado': la consulta solo selecciona esa fila.
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', coalesce(
          nullif(btrim(r.original_payload->>'id_pauta'), ''),
          'grok_pautas:' || r.row_key
        ),
        'product_name', r.original_payload->>'nombre_comercial',
        'manufacturer', r.original_payload->>'fabricante',
        'product_url', r.original_payload->>'url_plm',
        'presentation', r.original_payload->>'presentacion_exacta',
        'registro', r.original_payload->>'registro_sanitario',
        'ingredients', r.original_payload->>'principio_activo',
        'ingredient_amount', r.original_payload->>'cantidad_pa',
        'ingredient_unit', r.original_payload->>'unidad_pa',
        'ingredient_base', r.original_payload->>'base_pa',
        'species', r.original_payload->>'especie',
        'stage', r.original_payload->>'categoria_etapa',
        'indication', r.original_payload->>'indicacion',
        'age_weight_limits', r.original_payload->>'restricciones_edad_peso',
        'literal', r.original_payload->>'posologia_literal',
        'route', r.original_payload->>'via',
        'dose_amount', r.original_payload->>'cantidad_admin',
        'dose_unit', r.original_payload->>'unidad_admin',
        'dose_reference', r.original_payload->>'referencia',
        'rule', r.original_payload->>'tipo_regla',
        'interval', r.original_payload->>'intervalo',
        'duration', r.original_payload->>'duracion',
        'applications', r.original_payload->>'num_aplicaciones',
        'repeat_conditions', r.original_payload->>'condiciones_repetir',
        'site_max', r.original_payload->>'maximo_dosis_sitio',
        'weight_bands', r.original_payload->>'bandas_peso',
        'tablet_split', r.original_payload->>'fraccionar_tabletas',
        'contraindications', r.original_payload->>'contraindicaciones',
        'withdrawal', r.original_payload->>'tiempo_retiro',
        'evidence_url', r.original_payload->>'url_evidencia',
        'evidence_section', r.original_payload->>'seccion_pdf',
        'consulted_at', r.original_payload->>'fecha_consulta',
        'discrepancies', r.original_payload->>'discrepancias',
        'state', r.original_payload->>'estado_pauta',
        'notes', r.original_payload->>'notas',
        'review_status', 'validado',
        'source', 'remote',
        'warnings', '[]'::jsonb
      )
      order by r.row_key
    ),
    '[]'::jsonb
  )
  into v_payload
  from vetdosis_reference_staging.raw_intake_rows r
  join private.catalog_review_global_status gs
    on gs.source_catalog = 'grok_pautas'
   and gs.source_key = 'grok_pautas:' || r.row_key
  where r.source_filename = 'Pautas_VetDosis_MAESTRO.csv'
    and gs.status = 'validado';

  v_json := v_payload::text;
  v_hash := encode(sha256(convert_to(v_json, 'UTF8')), 'hex');

  if p_known_hash is not null and p_known_hash = v_hash then
    return jsonb_build_object(
      'schema_version', 'catalog_snapshot.v1',
      'catalog_version', v_version,
      'sha256', v_hash,
      'unchanged', true
    );
  end if;

  return jsonb_build_object(
    'schema_version', 'catalog_snapshot.v1',
    'catalog_version', v_version,
    'generated_at', now(),
    'sha256', v_hash,
    'pautas_json', v_json
  );
end;
$$;

revoke all on function public.catalog_snapshot(uuid, text) from public, anon;
grant execute on function public.catalog_snapshot(uuid, text) to authenticated;
