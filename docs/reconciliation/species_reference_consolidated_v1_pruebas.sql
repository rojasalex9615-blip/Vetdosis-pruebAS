-- Pruebas only. Documentary reference library; retain source rows and literal ranges.
-- No patient data, no automatic interpretation, no inferred taxonomy or unit conversion.
CREATE VIEW vetdosis_reference_staging.species_reference_consolidated_v1
WITH (security_invoker=true) AS
WITH raw AS (
 SELECT r.*, CASE WHEN r.original_payload->>'Tipo'='EXÓTICOS / FISIOLOGÍA'
 AND pg_input_is_valid(r.original_payload->>'Registro literal completo JSON','jsonb')
 THEN (r.original_payload->>'Registro literal completo JSON')::jsonb END doc
 FROM vetdosis_reference_staging.raw_intake_rows r
 WHERE r.source_filename IN ('capturas-perez','capturas-martinez','capturas-ortiz','capturas-exoticos','labforvets','acuicultura-fao','msd-2024','constantes.p60.v1.csv')
 OR (r.source_sheet='Exóticos complementos' AND r.original_payload ? 'Grupo')
 OR r.original_payload->>'Tipo'='EXÓTICOS / FISIOLOGÍA'
 OR (r.source_sheet='Qwen 505' AND r.original_payload->>'Clase' IN ('FIS','LAB'))
), extracted AS (
 SELECT 'raw:'||id::text source_key,source_filename,source_sheet,source_row,
 coalesce(doc->>'Área',doc->>'Grupo',original_payload->>'Grupo',original_payload->>'Clase',original_payload->>'section','FIS') source_category,
 coalesce(doc->>'Especie',doc->>'Especie según fuente',original_payload->>'species',original_payload->>'Especie',original_payload->>'especie') species_literal,
 coalesce(doc->>'Nombre científico según fuente',doc->>'Taxón',original_payload->>'Taxón según fuente') taxon_literal,
 coalesce(doc->>'Parámetro',original_payload->>'parameter',original_payload->>'Parámetro',original_payload->>'parametro') parameter_literal,
 coalesce(doc->>'Valor mínimo',doc->>'Mínimo',original_payload->>'min',original_payload->>'Mín.') min_literal,
 coalesce(doc->>'Valor máximo',doc->>'Máximo',original_payload->>'max',original_payload->>'Máx.') max_literal,
 coalesce(doc->>'Unidad',original_payload->>'unit',original_payload->>'Unidad',original_payload->>'Unidad original',original_payload->>'unidad') unit_literal,
 coalesce(original_payload->>'literal',original_payload->>'valor_literal',original_payload->>'Valor literal destacado') value_literal,
 concat_ws(' · ',nullif(doc->>'Condiciones/notas',''),nullif(doc->>'Condición/precisión',''),nullif(original_payload->>'notes',''),nullif(original_payload->>'Notas',''),nullif(original_payload->>'Observación',''),nullif(original_payload->>'nota',''),nullif(original_payload->>'edad',''),nullif(original_payload->>'condiciones_medicion','')) conditions_literal,
 coalesce(doc->>'Obra',original_payload->>'source',original_payload->>'Fuente',original_payload->>'fuente',original_payload->>'Obra',original_payload->>'Obra / fuente') source_title,
 NULL::text source_url,
 jsonb_build_object('raw_id',id,'row_key',row_key,'sha256',row_sha256,'file',source_filename,'sheet',source_sheet,'row',source_row,'page',coalesce(doc->>'Página PDF',original_payload->>'Página PDF',original_payload->>'pagina_pdf'),'printed_page',doc->>'Página impresa','table',coalesce(doc->>'Tabla',original_payload->>'Tabla',original_payload->>'cuadro')) provenance,
 original_payload,review_state source_review_state
 FROM raw
 UNION ALL
 SELECT 'decision:'||id,'Fuente externa contrastada',NULL,NULL,section,species,NULL,parameter,min_value,max_value,unit,NULL,rationale,source_title,source_url,jsonb_build_object('decision_id',id,'checked_on',checked_on,'url',source_url),to_jsonb(d),review_state FROM vetdosis_reference_staging.reference_display_decisions d WHERE section IN ('fisiologia','laboratorio')
), classified AS (
 SELECT *,CASE
 WHEN source_filename='acuicultura-fao' OR parameter_literal ~* 'temperatura ambient' THEN 'environmental'
 WHEN source_category IN ('laboratorio','LAB','Bioquímica','Bioquímica sérica','Hematología','Hematología por sexo') THEN 'laboratory'
 WHEN source_category IN ('Reproducción','Reproducción y manejo') OR parameter_literal ~* '^(gestación|incubación|pubertad|ciclo estral|duración del estro|madurez sexual|camadas por año|crías por camada|tamaño de camada|destete|apertura de ojos|peso al nacimiento)' THEN 'reproduction'
 WHEN parameter_literal IN ('Lactato','pH sanguíneo','Tiempo de coagulación capilar') THEN 'laboratory'
 WHEN source_category IN ('fisiologia','FIS','Fisiología') THEN 'physiology'
 ELSE 'unclassified' END reference_domain
 FROM extracted
)
SELECT *,false automatic_interpretation_allowed,false clinical_reference_approved FROM classified;
REVOKE ALL ON vetdosis_reference_staging.species_reference_consolidated_v1 FROM PUBLIC,anon,authenticated;
CREATE VIEW vetdosis_reference_staging.physiological_constants_consolidated_v1 WITH (security_invoker=true) AS
SELECT * FROM vetdosis_reference_staging.species_reference_consolidated_v1 WHERE reference_domain IN ('physiology','reproduction','environmental');
REVOKE ALL ON vetdosis_reference_staging.physiological_constants_consolidated_v1 FROM PUBLIC,anon,authenticated;
COMMENT ON VIEW vetdosis_reference_staging.physiological_constants_consolidated_v1 IS 'Documentary physiology, reproduction and environmental references; filter reference_domain to prevent confusing environmental and body parameters. No automatic interpretation.';
