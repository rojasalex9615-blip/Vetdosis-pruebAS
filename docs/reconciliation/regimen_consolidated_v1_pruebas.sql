-- Pruebas only. Documentary regimen evidence; no automatic clinical use.
CREATE VIEW vetdosis_reference_staging.regimen_consolidated_v1 WITH (security_invoker=true) AS
WITH records AS (
SELECT 'plm:'||r.id::text source_key,'PLM'::text source_family,'commercial'::text regimen_kind,
 'plm:'||p.id::text commercial_source_key,NULL::text ingredient_source_key,p.product_name display_name,r.species_label species_literal,r.indication_label indication_literal,r.administration_route route_literal,r.label_instruction_summary dose_literal,r.frequency_text interval_literal,NULL::text duration_literal,
 jsonb_build_object('amount',r.amount,'unit',r.amount_unit,'per_weight_kg',r.per_weight_kg,'type',r.label_dosing_type) structured_original,
 jsonb_build_object('url',r.source_url,'regimen_key',r.regimen_key,'checked',r.source_checked_on) provenance,to_jsonb(r) original_payload
FROM vetdosis_reference_staging.commercial_label_regimens r LEFT JOIN vetdosis_reference_staging.commercial_products_intake p USING(product_url)
UNION ALL
SELECT 'grok:'||r.id::text,'Grok','commercial','plm:'||p.id::text,NULL,r.original_payload->>'nombre_comercial',r.original_payload->>'especie',r.original_payload->>'indicacion',r.original_payload->>'via',r.original_payload->>'posologia_literal',r.original_payload->>'intervalo',r.original_payload->>'duracion',
 NULL,jsonb_build_object('file',r.source_filename,'sheet',r.source_sheet,'row',r.source_row,'row_key',r.row_key,'sha256',r.row_sha256),r.original_payload
FROM vetdosis_reference_staging.raw_intake_rows r LEFT JOIN vetdosis_reference_staging.commercial_products_intake p ON p.product_url=r.original_payload->>'url_plm' WHERE r.source_sheet='Pautas'
UNION ALL
SELECT 'ramsey:'||r.id::text,'Ramsey','pharmacological',NULL,NULL,r.principio_activo,r.especie_original,r.indicacion,r.via,r.dosis_original,r.frecuencia,r.duracion,
 jsonb_build_object('min',r.dosis_min,'max',r.dosis_max,'unit',r.unidad_original,'normalized_unit',r.unidad_normalizada,'rule',r.dosis_regla),jsonb_build_object('work',r.referencia_obra,'author',r.referencia_autor,'year',r.referencia_anio,'location',r.referencia_ubicacion,'file',r.origen_archivo,'row',r.origen_fila),to_jsonb(r)
FROM private.vetdosis_ramsey_pautas_revision r
UNION ALL
SELECT 'farmacologico:'||r.id,'Farmacologico','pharmacological',NULL,'farmacologico:'||p.id,p.principio_activo,r.especie,r.indicacion,r.via,r.dosis_original,r.intervalo,r.duracion,
 jsonb_build_object('min',r.dosis_min,'max',r.dosis_max,'unit',r.unidad_original,'rule',r.regla,'basis',r.base_calculo),jsonb_build_object('author',r.autor,'title',r.titulo,'edition',r.edicion,'year',r.anio,'page',r.edicion_pagina,'section',r.seccion),to_jsonb(r)
FROM public.vetdosis_farmacologico_pautas r LEFT JOIN public.vetdosis_farmacologico_principios p ON p.id=r.id_farmaco
UNION ALL
SELECT 'virbac:'||r.id,'Virbac','commercial','virbac:'||p.id,NULL,p.nombre,r.especie,r.indicacion,r.via,NULL,NULL,NULL,
 jsonb_build_object('volume',r.vol_cantidad,'volume_unit',r.vol_unidad,'weight_kg',r.vol_peso_kg,'fixed_amount',r.cantidad_fija,'fixed_unit',r.cantidad_fija_unidad,'mix_value',r.mezcla_valor,'mix_unit',r.mezcla_unidad,'frequency_hours',r.frecuencia_horas,'duration_min_days',r.duracion_dias_min,'duration_max_days',r.duracion_dias_max,'single_dose',r.dosis_unica),jsonb_build_object('product_id',r.producto_id,'file',p.fuente,'page',p.fuente_pagina),to_jsonb(r)
FROM private.vetdosis_virbac_producto_dosis r LEFT JOIN private.vetdosis_virbac_productos p ON p.id=r.producto_id
UNION ALL
SELECT 'laboratorios:'||r.id::text,'Laboratorios','commercial','laboratorios:'||r.id::text,NULL,r.nombre_comercial,r.especies,r.indicaciones,r.via_administracion,r.dosis,NULL,NULL,NULL,jsonb_build_object('file',r.archivo_origen,'sha256',r.archivo_sha256,'row',r.fila_csv),to_jsonb(r) FROM private.vetdosis_catalogos_laboratorios_revision r WHERE nullif(btrim(r.dosis),'') IS NOT NULL
UNION ALL
SELECT 'mederilab:'||r.id::text,'MederiLab','commercial','mederilab:'||r.id::text,NULL,r.nombre_comercial,r.especies,r.indicaciones,r.via_administracion,r.dosis,NULL,NULL,NULL,jsonb_build_object('file',r.archivo_origen,'sha256',r.archivo_sha256,'row',r.fila_csv),to_jsonb(r) FROM private.vetdosis_mederilab_catalogo_revision r WHERE nullif(btrim(r.dosis),'') IS NOT NULL
UNION ALL
SELECT 'zoetis_holland:'||r.id::text,'Zoetis/Holland','commercial','zoetis_holland:'||r.id::text,NULL,r.nombre_comercial,r.especies,r.indicaciones,r.via_administracion,r.dosis,NULL,NULL,NULL,jsonb_build_object('file',r.archivo_origen,'sha256',r.archivo_sha256,'row',r.fila_csv),to_jsonb(r) FROM private.vetdosis_zoetis_holland_catalogo_revision r WHERE nullif(btrim(r.dosis),'') IS NOT NULL
)
SELECT *, 'documentary_pending_review'::text review_state,false clinical_calculation_allowed,false patient_assignment_allowed FROM records;
REVOKE ALL ON vetdosis_reference_staging.regimen_consolidated_v1 FROM PUBLIC,anon,authenticated;
COMMENT ON VIEW vetdosis_reference_staging.regimen_consolidated_v1 IS 'Internal documentary source records, not deduplicated or approved. Structured values are original, not normalized or executable.';
