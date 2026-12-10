-- Pruebas only. Clinical laboratory reference evidence, not patient results.
CREATE VIEW vetdosis_reference_staging.laboratory_reference_consolidated_v1 WITH (security_invoker=true) AS
SELECT * FROM vetdosis_reference_staging.species_reference_consolidated_v1 WHERE reference_domain='laboratory';
REVOKE ALL ON vetdosis_reference_staging.laboratory_reference_consolidated_v1 FROM PUBLIC,anon,authenticated;
COMMENT ON VIEW vetdosis_reference_staging.laboratory_reference_consolidated_v1 IS 'Documentary laboratory reference evidence. Original units, source and conditions retained; no automatic patient interpretation.';
-- Literal alternatives only, never infer equivalence across taxa, methods or units.
CREATE VIEW vetdosis_reference_staging.species_reference_literal_variants_v1 WITH (security_invoker=true) AS
SELECT reference_domain,lower(btrim(species_literal)) species_key,lower(btrim(parameter_literal)) parameter_key,btrim(unit_literal) unit_key,
 count(*) evidence_count,
 count(DISTINCT jsonb_build_array(nullif(btrim(min_literal),''),nullif(btrim(max_literal),''),CASE WHEN nullif(btrim(min_literal),'') IS NULL AND nullif(btrim(max_literal),'') IS NULL THEN nullif(btrim(value_literal),'') END)) literal_variant_count,
 array_agg(source_key ORDER BY source_key) source_keys
FROM vetdosis_reference_staging.species_reference_consolidated_v1
GROUP BY 1,2,3,4
HAVING count(DISTINCT jsonb_build_array(nullif(btrim(min_literal),''),nullif(btrim(max_literal),''),CASE WHEN nullif(btrim(min_literal),'') IS NULL AND nullif(btrim(max_literal),'') IS NULL THEN nullif(btrim(value_literal),'') END))>1;
REVOKE ALL ON vetdosis_reference_staging.species_reference_literal_variants_v1 FROM PUBLIC,anon,authenticated;
COMMENT ON VIEW vetdosis_reference_staging.species_reference_literal_variants_v1 IS 'Review queue of literal differences; not confirmed conflicts or harmonized reference intervals.';
