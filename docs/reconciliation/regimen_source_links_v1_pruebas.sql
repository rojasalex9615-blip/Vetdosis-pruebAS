-- Explicit monograph identity, never infer from name.
CREATE VIEW vetdosis_reference_staging.regimen_source_links_v1 WITH (security_invoker=true) AS
SELECT source_key,commercial_source_key,ingredient_source_key,'existing_source_key'::text link_method FROM vetdosis_reference_staging.regimen_consolidated_v1 WHERE commercial_source_key IS NOT NULL OR ingredient_source_key IS NOT NULL
UNION ALL
SELECT 'ramsey:'||r.id::text,NULL,'ramsey:'||m.id::text,'unique_monograph_id'
FROM private.vetdosis_ramsey_pautas_revision r JOIN (SELECT monografia_id,min(id) id FROM private.vetdosis_ramsey_monografias_revision GROUP BY monografia_id HAVING count(*)=1) m USING(monografia_id);
REVOKE ALL ON vetdosis_reference_staging.regimen_source_links_v1 FROM PUBLIC,anon,authenticated;
