-- Pruebas only. Read model of source identities, not a clinical catalog.
-- Preserve each source's stable key; cross-source identity is not yet adjudicated.
-- Source tables and existing calculator eligibility remain unchanged.
CREATE VIEW vetdosis_reference_staging.commercial_catalog_consolidated_v1
WITH (security_invoker=true) AS
WITH registry AS (
 SELECT p.id,p.registration_key,p.jurisdiction,e.product_name_literal,e.holder_literal,e.species_literal,e.registry_edition,e.page_number,e.table_row,e.raw_row_id
 FROM vetdosis_reference_staging.registry_products p
 LEFT JOIN LATERAL (
  SELECT x.* FROM vetdosis_reference_staging.registry_product_evidence x
  WHERE x.product_id=p.id
  ORDER BY (nullif(btrim(x.product_name_literal),'') IS NULL),x.registry_edition DESC NULLS LAST,x.page_number NULLS LAST,x.table_row NULLS LAST,x.raw_row_id
  LIMIT 1
 ) e ON true
), unified AS (
 SELECT 'senasica:'||id::text AS source_key,'SENASICA'::text AS source_family,id::text AS source_id,
 nullif(btrim(product_name_literal),'') AS display_name,holder_literal AS manufacturer,registration_key AS registration_literal,jurisdiction,
 NULL::text AS ingredients_literal,NULL::text AS concentration_literal,NULL::text AS presentation_literal,NULL::text AS dosage_form,species_literal,
 jsonb_build_object('edition',registry_edition,'page',page_number,'row',table_row,'raw_row_id',raw_row_id,'registry_id',id) AS provenance
 FROM registry
 UNION ALL
 SELECT 'plm:'||i.id::text,'PLM',i.id::text,i.product_name,i.manufacturer_raw,e.registration_reference,NULL,
 i.substances_raw,e.concentration_fact,e.presentation_fact,i.dosage_form,array_to_string(e.target_species,', '),
 jsonb_build_object('url',i.product_url,'file',i.source_file,'page',i.source_page)
 FROM vetdosis_reference_staging.commercial_products_intake i
 LEFT JOIN vetdosis_reference_staging.commercial_product_enrichment e USING(product_url)
 UNION ALL
 SELECT 'virbac:'||id,'Virbac',id,nombre,fabricante,registro,NULL,NULL,NULL,presentaciones,forma_farmaceutica,array_to_string(especies_catalogo,', '),
 jsonb_build_object('file',fuente,'page',fuente_pagina)
 FROM private.vetdosis_virbac_productos
 UNION ALL
 SELECT 'mederilab:'||id::text,'MederiLab',id::text,nombre_comercial,laboratorio,registro,NULL,principios_activos,concentracion,presentacion,NULL,especies,
 jsonb_build_object('file',archivo_origen,'sha256',archivo_sha256,'row',fila_csv)
 FROM private.vetdosis_mederilab_catalogo_revision
 UNION ALL
 SELECT 'zoetis_holland:'||id::text,'Zoetis/Holland',id::text,nombre_comercial,laboratorio,registro,jurisdiccion_registro,principios_activos,concentracion,presentacion,NULL,especies,
 jsonb_build_object('file',archivo_origen,'sha256',archivo_sha256,'row',fila_csv)
 FROM private.vetdosis_zoetis_holland_catalogo_revision
 UNION ALL
 SELECT 'laboratorios:'||id::text,'Laboratorios',id::text,nombre_comercial,laboratorio,registro,NULL,principios_activos,concentracion,presentacion,NULL,especies,
 jsonb_build_object('file',archivo_origen,'sha256',archivo_sha256,'row',fila_csv)
 FROM private.vetdosis_catalogos_laboratorios_revision
)
SELECT *, 'documentary_pending_identity_review'::text AS review_state,
 false AS clinical_calculation_allowed,false AS patient_assignment_allowed,
 nullif(btrim(display_name),'') IS NOT NULL AS display_candidate
FROM unified;
REVOKE ALL ON vetdosis_reference_staging.commercial_catalog_consolidated_v1 FROM PUBLIC, anon, authenticated;
COMMENT ON VIEW vetdosis_reference_staging.commercial_catalog_consolidated_v1 IS 'Pruebas internal source-identity consolidation; not deduplicated across sources; no clinical actions; full original registry evidence remains in registry_product_evidence.';
