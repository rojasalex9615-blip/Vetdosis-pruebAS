# Revisión documental de anestesia geriátrica

La sección `Revisión geriátrica (solo referencia)` se integra en la pantalla existente de Anestesia y analgesia. El catálogo se conserva como transcripción de revisión: 80 filas de dosis, 24 alertas, 13 parámetros de monitorización, 6 fuentes y 4 referencias complementarias. El JSON mantiene el SHA-256 del archivo fuente declarado en su metadata.

El catálogo está marcado `no_validado`, su propósito es `revision_profesores` y no habilita cálculos. No debe convertirse en pauta, recomendación, orden médica ni dato clínico del expediente. Las advertencias, unidades, nombres y referencias se muestran desde los campos originales; la pantalla no normaliza ni reconcilia discrepancias.

## Validación clínica pendiente

- Cotejar el original de Irish Veterinary Journal 2008 y completar la extracción de AAHA Senior Care 2023, ACVAA Monitoring 2025 y AAHA Anesthesia 2020.
- Recuperar el documento original de UCM a partir de las capturas incompletas y verificar los renglones cuya unidad o vía no es visible.
- Resolver contra fuentes primarias el conflicto de acepromacina y las unidades dudosas, incluyendo alprazolam felino, propofol en infusión y efedrina.
- Hacer revisión veterinaria de las 80 pautas, 24 alertas y 13 parámetros; ninguna cifra de monitorización ni dosis se considera validada por estar visible en la interfaz.
- Completar la carga documental en el esquema de revisión `vetdosis_reference_staging`. Esta entrega no ejecuta escrituras, DDL ni migraciones en Supabase.

La pantalla no incorpora una exportación. Si se añade exportación, `Notas / contraindicaciones`, `Fuente`, el número de fila original y el estado de revisión deben viajar junto con cada pauta; no se deben exportar solo los campos numéricos. La conservación de advertencias y referencias se coordina con el trabajo de tabla acumulativa #221.
