# Presencia de funciones en QA · dictado y OCR

Propuesta incremental sobre #330; no migración aplicada, no captura real. Dos claves cerradas:
- `feature_dictation_text`: texto no vacío entregado al borrador por el dictado (incluye resultados parciales aceptados en el campo), no equivale a transcripción final, revisión ni guardado. Puntos: DictationField y EventForm.
- `feature_ocr_text`: resultado de lectura no vacío (DoseLabelScannerScreen y PersonalDoseScreen), no equivale a medicamento identificado, cálculo correcto ni aprobación clínica.

Se cuenta presencia diaria por cuenta/plataforma/clave, deduplicada en servidor y cliente, no número de usos. El panel separa funciones y aperturas de módulos; no interpreta ausencia como cero. No incluye audio, texto reconocido, imágenes, nombres, prompts, resultados ni identificadores de paciente. Registra sólo después de un resultado local no vacío; el inicio de interacción debe haber sido consentido y la autorización/identidad debe mantenerse hasta la entrega. Fallos/cancelaciones no suman. Sin cola offline de resultados.

El RPC nuevo está cerrado por ACL a anon y authenticated; sólo ensayo temporal autorizado, cuenta clasificada test, aviso QA exacto, consentimiento y política global OFF. El cliente anterior y el backend anterior siguen funcionando: un RPC nuevo ausente/denegado no modifica la captura de módulo ni el flujo clínico. Para uso real se exige aviso revisado, soporte explícito y versión de servidor/cliente aprobada; no cambiar la condición de QA sin revisión. El contrato de métricas agregado ya devuelve claves presentes; la UI no muestra resultados de QA como externos. No activar por este documento.

Pendientes: acciones de IA (conciliar con trabajo Astra #327), cálculos completados, generación de documentos y RPBI; cada uno necesita un punto de éxito comprobable y pruebas independientes. No inferir éxito de apertura, ni contabilizar datos clínicos. QA real Android/web y revisión CodeRabbit siguen pendientes.
