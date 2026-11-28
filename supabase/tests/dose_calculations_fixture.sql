-- Synthetic pharmacological rows for isolated tests only. Not clinical guidance.
create table public.synthetic_dose_sources(data jsonb not null);
insert into public.synthetic_dose_sources values
('{"id":"SYN-MASS","id_farmaco":"SYN","especies":["Perro"],"especie":"Perro","dosis_original":"2,5–5","unidad_original":"mg/kg","dosis_min":"2.5","dosis_max":"5","base_calculo":"masa","autor":"Fuente sintética","titulo":"Solo pruebas","anio":2026}'),
('{"id":"SYN-VOL","id_farmaco":"SYN","especies":["Perro"],"especie":"Perro","dosis_original":"0,5","unidad_original":"mL/kg","dosis_min":"0.5","dosis_max":"0.5","base_calculo":"volumen","autor":"Fuente sintética","titulo":"Solo pruebas","anio":2026}'),
('{"id":"SYN-AREA","id_farmaco":"SYN","especies":["Perro"],"especie":"Perro","dosis_original":"2","unidad_original":"mg/m²","dosis_min":"2","base_calculo":null,"autor":"Fuente sintética","titulo":"Solo pruebas","anio":2026}');
create view public.vetdosis_farmacologico_pautas as
select (data->>'id')::text id, (data->>'id_farmaco')::text id_farmaco,
 data->'especies' especies,data->>'especie' especie,data->>'dosis_original' dosis_original,
 data->>'unidad_original' unidad_original,data->>'dosis_min' dosis_min,data->>'dosis_max' dosis_max,
 data->>'base_calculo' base_calculo,data->>'autor' autor,data->>'titulo' titulo,(data->>'anio')::integer anio
from public.synthetic_dose_sources;
create view public.vetdosis_farmacologico_principios as select 'SYN'::text id,'Referencia sintética'::text principio_activo;
create view public.vetdosis_farmacologico_version as select 1 id,'test-v1'::text version;
