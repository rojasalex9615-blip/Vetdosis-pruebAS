# Reintento exitoso: cotejo nominal Gemini SOL-02/03
Complementa grok_gemini_coverage_20261210.md: la consulta conjunta falló, pero se ejecutaron ocho consultas por separado en Pruebas. El estado "cobertura Gemini NO verificada" del primer informe queda precisado por este resultado de cobertura nominal parcial.
Normalización: minúsculas, transliteración áéíóúüñ a aeiouun, eliminación de separadores. Coincidencia de nombre únicamente, sin validar identidad, concentración, fabricante o especie.
| Archivo | Filas | Nombre PLM | Nombre SENASICA | Ninguno de los dos |
|---|---:|---:|---:|---:|
| Agrovet Market |122|17|26|91|
| Andoci |29|19|20|9|
| Vets Pharma |54|26|43|8|
| MederiLab |189|41|63|117|
| Zoetis/Holland |132|0|70|62|
| Aranda Pets |42|31|24|8|
| Riverfarma |35|28|30|4|
| InnoPharma |50|0|42|8|
| Total |653|162|318|307|
Columnas PLM/SENASICA no son disjuntas. 346 filas tienen alguna coincidencia nominal. 307 no tienen coincidencia nominal con los dos catálogos examinados, no significa que estén ausentes de todas las tablas de Pruebas; MederiLab y Zoetis/Holland tienen tablas privadas independientes con 189 y 132 filas observadas. No crear duplicados ni activar datos clínicos. Pendiente cotejo de registros y fabricante, tablas privadas, presentaciones y las 5 filas no estándar Zoetis/Holland.
