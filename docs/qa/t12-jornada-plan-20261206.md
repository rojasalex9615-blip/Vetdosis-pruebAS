# T12 — matriz de jornada sintética preparada, no ejecutada

Encargo del tablón #31 comentario 7461561317. Preparada por la sesión Codex de #204/#205/#214 sobre #214 `b5cca31`. Esta matriz es un plan de aceptación, no un registro de actividad clínica ni una prueba Android completada.

## Fixtures y mediciones

Solo datos ficticios. Clínicas QA-A y QA-B; perfiles QA-MVZ, QA-AUX y QA-RECEPCIÓN con permisos definidos expresamente para el entorno de prueba. La matriz no crea cuentas, permisos, pacientes ni estancias. C01–C20 identifican consultas, P01–P20 sus pacientes y K01–K20 sus casos. Cada prueba debe registrar estos IDs junto con usuario, clínica, cita y episodio/procedimiento cuando corresponda. La coincidencia de nombres no sustituye identificadores.

Por cada acción registrar SHA, plataforma/dispositivo, fixture, ruta, estado local observado, resultado remoto observado, identificador de operación cuando exista, instante inicial/final, duración, pulsaciones, campos recapturados, error y evidencia. Las métricas no medidas quedan «sin medir», no cero. Al programar el ensayo se deben fijar condiciones de red, reinicio de proceso y reglas de permisos; no cambiar permisos reales de Ale.

## Veinte consultas

Todas están **no ejecutadas como jornada integrada**. La cobertura de widgets indicada en el inventario de #214 solo acredita esos componentes.

| Consulta / paciente / caso | Recorrido o interrupción | Criterio de aceptación | Dependencia |
| --- | --- | --- | --- |
| C01 / P01 / K01 | Agenda → paciente → caso → observación | Contexto original y una sola captura confirmada | T05 / backend de prueba |
| C02 / P02 / K02 | Perfil de solo lectura abre caso | Consulta permitida, escritura no disponible | Contrato de permisos |
| C03 / P03 / K03 | Consulta → estancia H01 | Estancia enlazada al mismo paciente/caso | #198 |
| C04 / P04 / K04 | Urgencia intercalada con episodio E04 | Volver al caso original sin mezclar episodios | Urgencias / T05 |
| C05 / P05 / K05 | RCP → nota → guardado local → reabrir | Nota local recuperada sin envío automático | RCP / almacenamiento nativo |
| C06 / P06 / K06 | Primer envío falla antes de confirmarse | Borrador y operación conservados | RCP / inyección de fallo |
| C07 / P07 / K07 | Servidor acepta, se pierde confirmación | Pendiente incierto; reintento explícito con misma operación | RCP / recibo remoto real |
| C08 / P08 / K08 | Confirmación seguida de reinicio | No reaparece pendiente ni ocurre reenvío | RCP / backend de prueba |
| C09 / P09 / K09 | Cambiar QA-A → QA-B con ruta abierta | No consultar ni escribir desde el callback antiguo | T05 / membresías ficticias |
| C10 / P10 / K10 | Cambiar identidad con ruta abierta | Cierre/bloqueo de contexto anterior | T05 / sesión ficticia |
| C11 / P11 / K11 | Cambiar rol durante atención | No continuar una acción sin permiso vigente | Permisos / backend de prueba |
| C12 / P12 / K12 | Entregar paciente ajeno al contexto | Rechazo antes de consultar casos | T05 |
| C13 / P13 / K13 | Caso → procedimiento anestésico A13 | Procedimiento unido al caso y paciente correctos | Anestesia / T05 |
| C14 / P14 / K14 | Abrir revisión anestésica histórica | Solo lectura, sin sobrescribir revisión | Anestesia |
| C15 / P15 / K15 | Alta → indicaciones → seguimiento | Conservar vínculo con K15 y distinguir alta de entrega | Contratos clínico/operativo |
| C16 / P16 / K16 | Entrega tras indicaciones confirmadas | Sin saltar requisitos ni duplicar cierre | Atención de citas |
| C17 / P17 / K17 | Consulta → estancia H04, red interrumpida | No presentar resultado incierto como confirmado | #198 |
| C18 / P18 / K18 | Consulta → precarga revisable de caja | Confirmación explícita antes de escritura | #199 |
| C19 / P19 / K19 | Pago simulado con respuesta incierta | Recibo/conciliación idempotentes y visibles | #199 / #189, sandbox |
| C20 / P20 / K20 | Revisión final de pendientes y cierre de caja | Conciliar confirmados/inciertos sin pérdida ni doble cobro | #199 / UX02 |

## Cinco estancias

Todas **no ejecutadas**. No se sustituye el parche de hospitalización por simulaciones que omitan su interfaz o persistencia.

| Estancia | Vínculo | Escenario | Criterio de aceptación | Dependencia |
| --- | --- | --- | --- | --- |
| H01 | P03 / K03 | Crear estancia desde caso y abrir expediente desde estancia | Mismo paciente/caso, sin volver a seleccionar ni duplicar expediente | #198 |
| H02 | P04 / K04 / E04 | Urgencia durante estancia | Mantener episodio/caso y volver a la estancia correcta | #198 / urgencias |
| H03 | P13 / K13 / A13 | Procedimiento y revisión histórica | Registro consultable sin sobrescribir historial | #198 / anestesia |
| H04 | P17 / K17 | Captura → fallo de red → cierre forzado → recuperar | Guardado local comprobado antes del cierre; estado incierto conservado | #198 |
| H05 | P18 / K18 | Cambio de usuario y posterior alta/conciliación | Aislamiento, permisos vigentes y operación única | #198 / #199 |

## Fallos de sincronización RCP y límite de la evidencia

La prueba incremental de #214 usa ClinicalDraftStore/Sembast en memoria y TestCipher simulado. El callback simula un primer fallo transitorio sin recibo y un segundo intento aceptado cuyo acuse se pierde. El tercer intento confirma. Se comprueban conservación local, operación/payload estables, ausencia de reenvío automático, contexto ajeno vacío y eliminación del pendiente únicamente después de confirmación explícita.

El conjunto de recibos del callback simulado define el contrato esperado y no demuestra idempotencia SQL. Falta ejecutar el contrato remoto real en un entorno aislado: pérdida de respuesta después del commit, repetición de la misma operación/payload y comprobación de un único evento y recibo; rechazo de otra identidad/clínica; manejo de payload discrepante para una operación reutilizada. No se han aplicado migraciones ni ejecutado estas verificaciones en Supabase en esta entrega.

## Condiciones para ejecutar y cerrar la jornada

- Disponer de entregas compatibles y revisadas de #198/#199, fixtures y contratos habilitados solo en el entorno autorizado.
- Verificar el SHA de la candidata. #217 incorpora el corte b5cca31 de #214; esta nueva prueba no se atribuye a ese SHA sin portado y ejecución posteriores.
- Separar resultados de widgets, SQL aislado, emulador y teléfono. El ensayo nativo anterior de RCP no equivale a esta jornada.
- Completar la matriz con evidencia y métricas reales. Documentar cada brecha y repetir únicamente los escenarios afectados por cambios o fallos.
- Sin aprobación implícita por CI verde, habilitación clínica por voto, cobros reales, publicación APK o modificaciones a producción/v17.
