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

## Cotejo documental parcial — 7 de diciembre de 2026

- La página de [Royal Canin Academy sobre anestesia en pacientes geriátricos](https://academy.royalcanin.com/en/veterinary/anesthesia-of-the-geriatric-patient) presenta la unidad del alprazolam para perro y gato como `mg/kg`. Esto coteja la unidad publicada, pero no valida la pauta ni resuelve la revisión veterinaria; la advertencia original del catálogo se conserva sin cambios.
- La ficha y el PDF de [Clinanesvet, número 20 (2020)](https://revistas-veterinaria.multimedica.es/clinanesvet/cambios-en-la-presion-arterial-durante-la-anestesia/) muestran las unidades consignadas para las filas de efedrina (bolo y CRI); coinciden con la transcripción del catálogo. Es un cotejo literal de esa fuente, no una recomendación ni una validación clínica.
- Se confirmó el alcance bibliográfico de [AAHA Senior Care 2023](https://www.aaha.org/resources/2023-aaha-senior-care-guidelines-for-dogs-and-cats/anesthetic-and-surgical-considerations/) y de las [guías ACVAA de monitorización 2025](https://pubmed.ncbi.nlm.nih.gov/40447502/). Son fuentes para completar la revisión perioperatoria y de monitorización; no sirven por sí solas para validar las dosis del catálogo.
- La fila de propofol TIVA de UCM sigue sin cotejo de unidad: la captura de origen está truncada y no se recuperó el documento completo. No se infiere ni se convierte la unidad.

Estos cotejos parciales no cambian valores, estado `no_validado`, `clinical_calculation_enabled: false` ni la condición de revisión educativa. El resto de las referencias y la revisión clínica permanecen pendientes.
