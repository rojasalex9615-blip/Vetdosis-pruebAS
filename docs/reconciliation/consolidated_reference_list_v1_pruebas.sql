-- Pruebas ONLY. Explicit documentary projection, not clinical decision support.
-- Existing beta membership + clinical.read grants are checked on every request.
CREATE FUNCTION private.consolidated_reference_list_v1(p_clinic uuid,p_section text,p_search text,p_offset integer,p_limit integer,p_parent_key text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path='' AS $$
DECLARE result jsonb;
BEGIN
 IF auth.uid() IS NULL OR p_clinic IS NULL
 OR p_section IS NULL OR p_section NOT IN ('products','ingredients','regimens','physiology','laboratory')
 OR p_offset IS NULL OR p_offset NOT BETWEEN 0 AND 100000 OR p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 50
 OR length(coalesce(p_search,''))>80 OR length(coalesce(p_parent_key,''))>1024
 OR (p_parent_key IS NOT NULL AND p_section NOT IN ('ingredients','regimens'))
 OR NOT EXISTS(SELECT 1 FROM public.clinic_members m WHERE m.clinic_id=p_clinic AND m.user_id=auth.uid() AND m.role IN ('admin','mvz'))
 OR private.permission_effective(p_clinic,auth.uid(),'clinical.read',NULL) IS NULL
 THEN RAISE EXCEPTION 'reference_review_access_denied' USING ERRCODE='42501'; END IF;
 IF coalesce(private.beta_mode(NULL,p_clinic,true)->>'mode','') NOT IN ('internal','active','sponsor_grace','read_export')
 THEN RAISE EXCEPTION 'beta_access_denied' USING ERRCODE='42501'; END IF;
 WITH entries AS (
 SELECT c.source_key,c.display_name title,c.source_family source,
 concat_ws(' ',c.display_name,c.manufacturer,c.registration_literal,c.ingredients_literal,c.species_literal) search_text,
 jsonb_build_object('manufacturer',c.manufacturer,'registration',c.registration_literal,'jurisdiction',c.jurisdiction,'ingredients',c.ingredients_literal,'concentration',c.concentration_literal,'presentation',c.presentation_literal,'form',c.dosage_form,'species',c.species_literal,'provenance',c.provenance) detail
 FROM vetdosis_reference_staging.commercial_catalog_consolidated_v1 c WHERE p_section='products' AND c.display_candidate
 UNION ALL
 SELECT i.source_key,i.display_name,i.source_family,concat_ws(' ',i.display_name,i.synonyms_literal),
 jsonb_build_object('synonyms',i.synonyms_literal,'commercial_source_key',i.commercial_source_key,'provenance',i.provenance)
 FROM vetdosis_reference_staging.active_ingredient_consolidated_v1 i WHERE p_section='ingredients' AND (p_parent_key IS NULL OR i.commercial_source_key=p_parent_key)
 UNION ALL
 SELECT r.source_key,coalesce(nullif(btrim(r.display_name),''),'Pauta sin nombre'),r.source_family,concat_ws(' ',r.display_name,r.species_literal,r.indication_literal,r.regimen_kind),
 jsonb_build_object('kind',r.regimen_kind,'species',r.species_literal,'indication',r.indication_literal,'route',r.route_literal,'dose',r.dose_literal,'interval',r.interval_literal,'duration',r.duration_literal,'structured_original',r.structured_original,'commercial_source_key',l.commercial_source_key,'ingredient_source_key',l.ingredient_source_key,'provenance',r.provenance)
 FROM vetdosis_reference_staging.regimen_consolidated_v1 r LEFT JOIN vetdosis_reference_staging.regimen_source_links_v1 l USING(source_key)
 WHERE p_section='regimens' AND (p_parent_key IS NULL OR l.commercial_source_key=p_parent_key OR l.ingredient_source_key=p_parent_key)
 UNION ALL
 SELECT r.source_key,concat_ws(' — ',r.species_literal,r.parameter_literal),r.source_title,concat_ws(' ',r.species_literal,r.taxon_literal,r.parameter_literal,r.source_title,r.reference_domain),
 jsonb_build_object('domain',r.reference_domain,'species',r.species_literal,'taxon',r.taxon_literal,'parameter',r.parameter_literal,'min',r.min_literal,'max',r.max_literal,'unit',r.unit_literal,'literal',r.value_literal,'conditions',r.conditions_literal,'source_url',r.source_url,'provenance',r.provenance)
 FROM vetdosis_reference_staging.species_reference_consolidated_v1 r
 WHERE (p_section='physiology' AND r.reference_domain IN ('physiology','reproduction','environmental')) OR (p_section='laboratory' AND r.reference_domain='laboratory')
 ), scoped AS (
 SELECT * FROM entries WHERE strpos(lower(coalesce(search_text,'')),lower(btrim(coalesce(p_search,''))))>0 OR btrim(coalesce(p_search,''))=''
 ), page AS (
 SELECT source_key,title,source,detail,'documentary_pending_review'::text review_state,false clinical_calculation_allowed,false patient_assignment_allowed,false automatic_interpretation_allowed
 FROM scoped ORDER BY lower(title),source_key LIMIT p_limit OFFSET p_offset
 )
 SELECT jsonb_build_object('items',coalesce(jsonb_agg(to_jsonb(page) ORDER BY lower(title),source_key),'[]'::jsonb),'total',(SELECT count(*) FROM scoped),'section',p_section,'documentary_only',true) INTO result FROM page;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION private.consolidated_reference_list_v1(uuid,text,text,integer,integer,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.consolidated_reference_list_v1(uuid,text,text,integer,integer,text) TO authenticated;
CREATE FUNCTION public.consolidated_reference_list_v1(p_clinic uuid,p_section text,p_search text DEFAULT '',p_offset integer DEFAULT 0,p_limit integer DEFAULT 30,p_parent_key text DEFAULT NULL)
RETURNS jsonb LANGUAGE sql STABLE SECURITY INVOKER SET search_path='' AS $$
 SELECT private.consolidated_reference_list_v1(p_clinic,p_section,p_search,p_offset,p_limit,p_parent_key);
$$;
REVOKE ALL ON FUNCTION public.consolidated_reference_list_v1(uuid,text,text,integer,integer,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.consolidated_reference_list_v1(uuid,text,text,integer,integer,text) TO authenticated;
COMMENT ON FUNCTION public.consolidated_reference_list_v1(uuid,text,text,integer,integer,text) IS 'Pruebas beta documentary-only catalog. Existing clinical.read and clinic membership required; paginated. No raw payload or patient actions.';
