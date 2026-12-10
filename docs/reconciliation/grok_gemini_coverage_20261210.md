# Cotejo Grok / Gemini — 2026-12-10
## Evidencia ejecutada en Pruebas (solo lectura)
Fuente Grok: https://docs.google.com/spreadsheets/d/1EK9xNsyof2NZMIzCwoJ2MIqMk0C-XCWTFCyReuYs_UQ/edit
- commercial_products_intake C2:C1385: 1,384 URLs distintas, todas presentes literalmente en staging.commercial_products_intake.
- APK_productos E2:E1000: 662 URLs distintas no vacías, todas presentes literalmente.
- raw_pautas_Grok_1197 C2:C1198: 1,197 row_key distintas, todas presentes en vetdosis_reference_staging.raw_intake_rows.
- APK_pautas_comerciales A2:H1198: 1,197 filas; exactamente una URL PLM distinta por fila al buscar en A:H. En 25 filas la URL no ocupa D; no corregir columnas clínicas automáticamente. 676 URLs distintas: 659 exactas; 16 candidatas por sufijo numérico PLM completo único; 1 sin candidato por sufijo.
- Candidato sin identificación: https://www.diccionarioveterinarioplm.com/helmicin_12-76-XXXX-10-43-2 . Conservar como evidencia y buscar ficha original; no inventar identificador.
- Coincidencias de URL/código no equivalen a equivalencia de pauta ni validación clínica. Las 563 pautas de etiqueta de staging y 1,197 pautas raw no deben sumarse ni considerarse equivalentes.
## Relevos Gemini
- SOL-01 https://drive.google.com/file/d/1FhqQcq1bC7AErZHWoa7Qy9cCk87_VBL0/view: 34 Virbac, 49 activos, 64 pautas, 47 dosis por activo, 63 retiros, 471 padrón (dos representaciones, no sumar).
- SOL-02 https://drive.google.com/file/d/1z_aMCCQaixVVlqQHzspk2g6rtUH9mxWz/view: versiones más completas Agrovet Market 122, Andoci 29, Vets Pharma 54 (205).
- SOL-03 https://drive.google.com/file/d/1o4cf0CTbBzEMxcemf0sN81c9F7TSVk7r/view: MederiLab 189, Zoetis/Holland 132, Aranda Pets 42, Riverfarma 35, InnoPharma 50 (448); Andoci 10 histórico ya incluido en 29.
- Se extrajeron las 653 filas de las ocho secciones CSV más completas con los recuentos esperados; cinco filas de Zoetis/Holland no tienen 10 columnas según el parser empleado; revisar antes de ingestión. La consulta conjunta de cotejo devolvió error interno; cobertura Gemini NO verificada. Reintentar por fabricante.
## Límites
No se alteró Supabase, Drive, v17, main, producción o Flutter. No se verificó todavía la inclusión de los productos en una APK ejecutable ni se ha identificado por separado el maestro citado de 1,341. Cotejo de Grok se refiere a exportación identificada de 3 dic. Siguiente: resolver identidad de 17 URLs, 25 filas desplazadas, conciliar Gemini por fabricante, catálogo único con trazabilidad y permisos de consulta; pruebas Flutter.
