begin;
CREATE OR REPLACE FUNCTION public.reference_review_list(p_clinic uuid, p_section text, p_search text DEFAULT ''::text, p_offset integer DEFAULT 0, p_limit integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare result jsonb;
begin
  if auth.uid() is null or p_section is null or p_section not in ('fisiologia','laboratorio','farmacologia')
    or p_offset is null or p_offset < 0 or p_limit is null or p_limit not between 1 and 50 or length(coalesce(p_search,'')) > 80
    or not exists (select 1 from public.clinic_members m
                   where m.clinic_id=p_clinic and m.user_id=auth.uid() and m.role in ('admin','mvz'))
    or private.permission_effective(p_clinic,auth.uid(),'clinical.read') is null
  then raise exception 'reference_review_access_denied'; end if;

  with raw_values(id,section,species,parameter,min_value,max_value,unit,source_title,source_url,notes,review_state,source_filename,source_sheet,source_row,rationale,transcripcion) as (
    select r.id::text,r.original_payload->>'section',r.original_payload->>'species',r.original_payload->>'parameter',r.original_payload->>'min',r.original_payload->>'max',r.original_payload->>'unit',r.original_payload->>'source',case when r.source_filename='msd-2024' then case when r.source_sheet='Hematología' then 'https://www.msdvetmanual.com/multimedia/table/hematology-complete-blood-count-reference-ranges' else 'https://www.msdvetmanual.com/multimedia/table/serum-biochemical-analysis-reference-ranges' end else null::text end,r.original_payload->>'notes',case when r.source_filename='msd-2024' and r.row_key like 'msd-complement-%' then 'fuente_contrastada_pendiente_mvz' else 'pendiente' end,r.source_filename,r.source_sheet,r.source_row,null::text,r.original_payload->>'literal'
    from vetdosis_reference_staging.raw_intake_rows r where r.source_filename in ('capturas-perez','capturas-martinez','capturas-ortiz','capturas-exoticos','labforvets','acuicultura-fao','msd-2024') and r.review_state='pending'
    union all
    select r.id::text, case when r.original_payload->>'Grupo' in ('Fisiología','Reproducción','Reproducción y manejo') then 'fisiologia' else 'laboratorio' end,
      r.original_payload->>'Especie', r.original_payload->>'Parámetro', r.original_payload->>'Mín.', r.original_payload->>'Máx.',
      r.original_payload->>'Unidad', r.original_payload->>'Obra', null::text,
      concat_ws(' · ',r.original_payload->>'Observación',r.original_payload->>'Taxón según fuente','Página PDF '||coalesce(r.original_payload->>'Página PDF','?'),'Tabla '||coalesce(r.original_payload->>'Tabla','?')),
      'pendiente',r.source_filename,r.source_sheet,r.source_row,null::text,null::text
    from vetdosis_reference_staging.raw_intake_rows r
    where r.source_sheet='Exóticos complementos' and r.original_payload ? 'Grupo'
    union all
    select r.id::text,'fisiologia',
      r.original_payload->>'especie',r.original_payload->>'parametro',r.original_payload->>'min',r.original_payload->>'max',
      r.original_payload->>'unidad',r.original_payload->>'fuente',null::text,
      concat_ws(' · ',r.original_payload->>'nota',r.original_payload->>'edad',r.original_payload->>'condiciones_medicion'),
      'pendiente',r.source_filename,r.source_sheet,r.source_row,null::text,r.original_payload->>'valor_literal'
    from vetdosis_reference_staging.raw_intake_rows r
    where r.source_filename='constantes.p60.v1.csv'
    union all
    select r.id::text id, 'fisiologia'::text section,
      d.doc->>'Especie' species, d.doc->>'Parámetro' parameter,
      d.doc->>'Valor mínimo' min_value, d.doc->>'Valor máximo' max_value,
      d.doc->>'Unidad' unit, d.doc->>'Obra' source_title,
      null::text source_url,
      concat_ws(' · ',nullif(d.doc->>'Condiciones/notas',''),
        'Página PDF '||coalesce(d.doc->>'Página PDF','?'),
        'Tabla '||coalesce(d.doc->>'Tabla','?')) notes,
      'pendiente'::text review_state, r.source_filename,
      r.source_sheet, r.source_row, null::text rationale, null::text transcripcion
    from vetdosis_reference_staging.raw_intake_rows r
    cross join lateral (select (r.original_payload->>'Registro literal completo JSON')::jsonb doc) d
    where r.original_payload->>'Tipo'='EXÓTICOS / FISIOLOGÍA'
    union all
    select r.id::text,
      case when r.original_payload->>'Categoría'='Constantes' then 'fisiologia' else 'laboratorio' end,
      r.original_payload->>'Especie', r.original_payload->>'Parámetro',
      r.original_payload->>'Mín.',r.original_payload->>'Máx.',
      r.original_payload->>'Unidad original',r.original_payload->>'Fuente',
      null::text,concat_ws(' · ',nullif(r.original_payload->>'Notas',''),
        case when r.original_payload->>'Otro intervalo'='Sí' then 'El archivo señala otro intervalo' end),
      'pendiente',r.source_filename,r.source_sheet,r.source_row,null::text,null::text
    from vetdosis_reference_staging.raw_intake_rows r
    where r.original_payload->>'Categoría' in
      ('Constantes','Hematología','Enzimas','Bioquímica','Metabolitos','Minerales','Endocrinología')
    union all
    select d.id,d.section,d.species,d.parameter,d.min_value,d.max_value,d.unit,
      d.source_title,d.source_url,d.rationale,d.review_state,
      'Fuente externa contrastada',null::text,null::integer,d.rationale,null::text
    from vetdosis_reference_staging.reference_display_decisions d
    union all
    select r.id::text id, 'farmacologia'::text section,
      concat_ws(' y ',
        case when r.original_payload->>'dosis_perros'='si' then 'Perros' end,
        case when r.original_payload->>'dosis_gatos'='si' then 'Gatos' end) species,
      'Monografia '||coalesce(nullif(r.original_payload->>'monografia_id',''),'?') parameter,
      ''::text min_value, ''::text max_value, ''::text unit,
      'Vademecum Farmacologico, 9. edicion, Parte A: perros y gatos (Ramsey, BSAVA)' source_title,
      'https://drive.google.com/file/d/1BHrKZw4FZjsyLxLCyb5pEg7PxPNTEqA9' source_url,
      concat_ws(' · ',
        'Pagina PDF '||coalesce(r.original_payload->>'pagina_inicio','?'),
        case when r.original_payload->>'revisar'='si' then 'El OCR marca esta monografia para revisar' end,
        'Dosis transcritas: perros='||coalesce(nullif(r.original_payload->>'dosis_perros',''),'no')
          ||', gatos='||coalesce(nullif(r.original_payload->>'dosis_gatos',''),'no')) notes,
      'pendiente'::text review_state,
      r.source_filename, r.source_sheet, r.source_row, null::text rationale,
      nullif(btrim(r.original_payload->>'dosis'),'') transcripcion
    from vetdosis_reference_staging.raw_intake_rows r
    where r.source_sheet='monografias'
      and r.original_payload->'procedencia'->>'pdf_sha256'='67c59a48b7858ccf4266f1fd7e1772439f78cafb1475b9c6069fd0c66b39b760'
  ), scoped as (
    select v.* from raw_values v where v.section=p_section
      and (coalesce(p_search,'')='' or v.species ilike '%'||p_search||'%'
        or (lower(p_search)='acuicultura' and v.source_filename='acuicultura-fao')
        or (lower(p_search)='porcin' and v.species ~* '(cerdo|porcin|sus scrofa)')
        or (lower(p_search)='aves' and v.species ~* '(ave|gallina|pollo|pavo|codorniz|pato|ganso|paloma|faisán|canario|periquito|cacatúa)')
        or v.parameter ilike '%'||p_search||'%'
        or v.source_title ilike '%'||p_search||'%')
  ), variants as (
    select coalesce(lower(species),'') species_key,coalesce(lower(parameter),'') parameter_key,coalesce(lower(unit),'') unit_key,
      count(distinct coalesce(min_value,'')||'|'||coalesce(max_value,'')||'|'||case when min_value is null and max_value is null then coalesce(transcripcion,'') else '' end) distinct_intervals
    from scoped group by 1,2,3
  ), marked as (
    select s.*,count(*) over(partition by lower(s.species),lower(s.parameter),lower(s.unit)) alternatives,
      v.distinct_intervals
    from scoped s join variants v on v.species_key=coalesce(lower(s.species),'')
      and v.parameter_key=coalesce(lower(s.parameter),'') and v.unit_key=coalesce(lower(s.unit),'')
  ), page as (
    select * from marked order by
      case when review_state='fuente_contrastada_pendiente_mvz' then 0 else 1 end,
      species,parameter,source_row nulls last,id
    limit p_limit offset p_offset
  )
  select jsonb_build_object('items',coalesce(jsonb_agg(to_jsonb(page) order by
      case when page.review_state='fuente_contrastada_pendiente_mvz' then 0 else 1 end,
      page.species,page.parameter,page.source_row nulls last,page.id),'[]'::jsonb),
      'total',(select count(*) from scoped)) into result from page;
  return result;
end $function$
;
commit;
