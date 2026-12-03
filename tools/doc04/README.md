# VD-DOC-04 · extractor de candidatos

Herramienta independiente para el PDF *Farmacología Veterinaria 2020* (Fuentes Hernández). No valida dosis ni modifica datos clínicos.

## Uso

Desde la raíz del repositorio, con Python 3.10+ y `PyMuPDF` instalado; `pdfplumber` es opcional para filas de tablas:

```bash
python -m pip install PyMuPDF pdfplumber
python tools/doc04/extract.py /ruta/privada/Fuentes2020_original.pdf /ruta/privada/doc04-salida --start-page 90 --end-page 99 \
  --prior-json /ruta/privada/VD-DOC-04_continuidad_v06.json \
  --prior-csv /ruta/privada/VD-DOC-04_registros_v06.csv
python -m unittest discover -s tools/doc04/tests -v
```

Los números de página de las opciones son **físicos y comienzan en 1**. Si se omite `--end-page`, procesa hasta el final del PDF. El valor predeterminado de inicio es 90, según continuidad v06 verificada. `--prior-json` comprueba SHA256 y `next_pdf`; `--prior-csv` comprueba IDs y que ninguna fila alcance la página inicial. Para una primera extracción distinta, indique `--start-page`. No coloque el PDF ni la salida en Git.

## Salida y continuidad

- `pages/NNNNN.json`: extracción atómica por página; al reiniciar, las páginas existentes no se vuelven a leer.
- `candidates.csv`: CSV consolidado y actualizado tras cada ejecución. Las filas tienen ID estable, SHA256 de la fuente, página física, página impresa detectada (vacía si no se identifica), localizador, texto y contexto originales, valores, unidades, incidencias y estado `candidate_unvalidated`.
- `checkpoint.json`: fuente, rango inicial, última página contigua, siguiente página y conteo. El programa comprueba el SHA256 antes de reutilizar páginas; rechaza una fuente o inicio diferente. El CSV y el checkpoint se reconstruyen a partir de páginas persistidas después de una interrupción.

La detección de tablas y figuras es candidata y exige cotejo visual. La página impresa solo se asigna si el número aparece aislado en el encabezado o pie. `incomplete_dose`, `ambiguous_unit` y `possible_duplicate` son alertas heurísticas; no corrigen ni normalizan el original. Se conservan variantes y no se atribuye contenido a celdas vacías. No use el CSV para prescripción o importación a Supabase.

## Estado de referencia

El tablón #31 reporta v06 hasta PDF 89 (impresa 84), siguiente PDF 90. El PDF original, el CSV v06 y el JSON de continuidad se abrieron desde la carpeta documental privada de Drive. El SHA256 del PDF coincide con v06 (`159c0a425c44ff39ea58e8e1066cfff6032de11e349834a75faf9b3bf1c29f73`); v06 contiene 39 filas y `next_pdf: 90`. La ejecución real en PDF 90–91 produjo 8 bloques candidatos, impresa 85–86, y dejó `next_page: 92`. Se comprobó que `100 000 U.I.` permanece junto en el bloque de PDF 91. Falta cotejo visual y clasificación atómica de esos bloques; ninguna fila es dato clínico validado.
