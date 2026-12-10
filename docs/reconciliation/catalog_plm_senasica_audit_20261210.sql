-- VetDosis: reconciliation audit, run ONLY against Pruebas.
-- Read-only. Candidate links are NOT clinical approvals or automatic merges.
-- One row per commercial product URL; preserve registry UUIDs and raw references.
-- Only entire, well-formed A/Q registration values qualify. Notes/multiple
-- registration numbers require manual inspection, not substring matching.
WITH commercial AS (
 SELECT i.product_url, i.product_name, i.manufacturer_raw, e.registration_reference,
 lower(regexp_replace(trim(i.product_name),'[^[:alnum:]]','','g')) AS name_key,
 lower(regexp_replace(trim(i.manufacturer_raw),'[^[:alnum:]]','','g')) AS holder_key,
 CASE WHEN trim(e.registration_reference) ~* '^[AQ][ -]?[0-9]{4}[ -]?[0-9]{3}$'
 THEN upper(regexp_replace(trim(e.registration_reference),'[^[:alnum:]]','','g')) END AS reg_key
 FROM vetdosis_reference_staging.commercial_products_intake i
 LEFT JOIN vetdosis_reference_staging.commercial_product_enrichment e USING(product_url)
), registry AS (
 SELECT DISTINCT p.id, p.registration_key,
 lower(regexp_replace(trim(e.product_name_literal),'[^[:alnum:]]','','g')) AS name_key,
 lower(regexp_replace(trim(e.holder_literal),'[^[:alnum:]]','','g')) AS holder_key
 FROM vetdosis_reference_staging.registry_products p
 LEFT JOIN vetdosis_reference_staging.registry_product_evidence e ON e.product_id=p.id
), candidates AS (
 SELECT c.product_url, r.id,
 coalesce(bool_or(c.reg_key=r.registration_key),false) AS registration_match,
 coalesce(bool_or(c.name_key=r.name_key AND nullif(c.name_key,'') IS NOT NULL),false) AS name_match,
 coalesce(bool_or(c.name_key=r.name_key AND nullif(c.name_key,'') IS NOT NULL
 AND c.holder_key=r.holder_key AND nullif(c.holder_key,'') IS NOT NULL),false) AS same_evidence_name_holder,
 coalesce(bool_or(c.reg_key=r.registration_key AND c.name_key=r.name_key AND nullif(c.name_key,'') IS NOT NULL),false) AS registration_name_match
 FROM commercial c JOIN registry r ON c.reg_key=r.registration_key
 OR (c.name_key=r.name_key AND nullif(c.name_key,'') IS NOT NULL)
 GROUP BY c.product_url,r.id
), summary AS (
 SELECT c.product_url,c.product_name,c.manufacturer_raw,c.registration_reference,
 count(k.id) FILTER (WHERE k.registration_match) AS registration_candidates,
 count(k.id) FILTER (WHERE k.name_match) AS name_candidates,
 count(k.id) FILTER (WHERE k.same_evidence_name_holder) AS name_holder_candidates,
 count(k.id) FILTER (WHERE k.registration_name_match) AS registration_name_candidates,
 coalesce(jsonb_agg(jsonb_build_object('registry_id',k.id,'registration_match',k.registration_match,'name_match',k.name_match,'same_evidence_name_holder',k.same_evidence_name_holder) ORDER BY k.id) FILTER (WHERE k.id IS NOT NULL),'[]'::jsonb) AS candidate_evidence
 FROM commercial c LEFT JOIN candidates k USING(product_url)
 GROUP BY c.product_url,c.product_name,c.manufacturer_raw,c.registration_reference
), classified AS (
 SELECT *, CASE WHEN registration_candidates=1 AND registration_name_candidates=1 THEN 'registration_and_name_candidate'
 WHEN registration_candidates=1 THEN 'registration_candidate_review_name'
 WHEN registration_candidates>1 THEN 'ambiguous_registration'
 WHEN name_holder_candidates=1 THEN 'name_holder_candidate'
 WHEN name_candidates=1 THEN 'name_only_candidate'
 WHEN name_candidates>1 THEN 'ambiguous_name'
 ELSE 'no_candidate' END AS reconciliation_state
 FROM summary
)
SELECT reconciliation_state,count(*) AS records FROM classified GROUP BY 1 ORDER BY 1;
-- For per-product review replace ONLY final SELECT with:
-- SELECT * FROM classified ORDER BY reconciliation_state,product_url;
-- Never hide unmatched registry or commercial records; preserve source identity.
-- Do not use this audit to create dosage data or validate a regimen.
