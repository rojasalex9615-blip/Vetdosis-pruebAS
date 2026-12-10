-- Pruebas only: preserve ingredient evidence, not clinical approval.
CREATE VIEW vetdosis_reference_staging.active_ingredient_consolidated_v1
WITH (security_invoker=true) AS
WITH records AS (
 SELECT 'senasica:'||jsonb_build_array(i.raw_row_id,i.ingredient_literal)::text AS source_key,'SENASICA'::text AS source_family,
 i.ingredient_literal AS display_name,NULL::text AS synonyms_literal,
 CASE WHEN (select count(distinct e.product_id) from vetdosis_reference_staging.registry_product_evidence e where e.raw_row_id=i.raw_row_id)=1
 THEN 'senasica:'||(select min(e.product_id::text) from vetdosis_reference_staging.registry_product_evidence e where e.raw_row_id=i.raw_row_id) END AS commercial_source_key,
 jsonb_build_object('raw_row_id',i.raw_row_id) AS provenance
 FROM vetdosis_reference_staging.registry_ingredient_evidence i
 UNION ALL
 SELECT 'qwen:'||id::text,'Qwen',principio_activo,sinonimos,NULL,jsonb_build_object('id',id,'original_id',id_farmaco_original,'block',bloque_origen)
 FROM private.vetdosis_qwen_farmacos_revision
 UNION ALL
 SELECT 'ramsey:'||id::text,'Ramsey',principio_activo,array_to_string(nombre_variantes,', '),NULL,jsonb_build_object('id',id,'monograph',monografia_id,'files',archivos,'pages',paginas)
 FROM private.vetdosis_ramsey_monografias_revision
 UNION ALL
 SELECT 'virbac:'||id,'Virbac',principio_activo,NULL,'virbac:'||producto_id,jsonb_build_object('id',id,'product_id',producto_id)
 FROM private.vetdosis_virbac_producto_activos
 UNION ALL
 SELECT 'index:'||id::text,'Indice',nombre_referencia,NULL,NULL,jsonb_build_object('id',id,'normalized_key',clave_normalizada)
 FROM private.vetdosis_indice_principios_revision
 UNION ALL
 SELECT 'farmacologico:'||id,'Farmacologico',principio_activo,sinonimos,NULL,jsonb_build_object('id',id,'block',bloque_origen)
 FROM public.vetdosis_farmacologico_principios
 UNION ALL
 SELECT 'component:'||id::text,'Componentes',ingrediente_original,NULL,NULL,jsonb_build_object('id',id,'source_system',fuente_sistema,'source_id',id_fuente,'position',posicion,'index_id',principio_indice_id,'link_method',metodo_vinculo)
 FROM private.vetdosis_productos_componentes_revision
)
SELECT *, 'documentary_pending_identity_review'::text AS review_state,false AS clinical_calculation_allowed
FROM records;
REVOKE ALL ON vetdosis_reference_staging.active_ingredient_consolidated_v1 FROM PUBLIC, anon, authenticated;
COMMENT ON VIEW vetdosis_reference_staging.active_ingredient_consolidated_v1 IS 'Internal source evidence only; literals may include mixtures, synonyms or duplicates; not a unique agent list. Explicit source links only; no dosage.';
