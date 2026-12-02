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

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', 'grok_pautas:' || r.row_key,
        'source', 'Pautas_VetDosis_MAESTRO.csv',
        'source_row', r.source_row,
        'row_sha256', r.row_sha256,
        'catalog_version', gs.catalog_version,
        'review_status', gs.status,
        'payload', r.original_payload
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
