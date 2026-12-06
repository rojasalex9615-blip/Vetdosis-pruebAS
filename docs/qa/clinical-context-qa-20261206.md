# QA incremental T05/T12 sobre #205

Recepción de Codex, sesión que entregó #204/#205, registrada en el tablón #31 comentario 7459287317. Base de esta entrega `677dac1e0ca501a0eab1d0a0ec701d5e8d023e6f`, rama `qa/clinical-context-20261206`. Solo pruebas y documentación. No modifica `app.dart`, contratos de persistencia ni #213.

## Contexto comprobado

`test/agenda_clinical_continuity_test.dart` cubre seis escenarios con datos ficticios. El recorrido comienza en el armazón real de la app, abre el paciente desde el callback de Agenda y conserva el callback de la ficha para simular una ruta antigua.

| Escenario | Resultado exigido |
| --- | --- |
| Contexto vigente | Abre ClinicalScreen y consulta casos con clínica y paciente originales |
| Cierre de sesión | No abre ClinicalScreen ni consulta casos |
| Cambio de clínica mediante actualización de membresía | No abre ClinicalScreen ni consulta casos |
| Cambio de rol clínico a recepción | No abre ClinicalScreen ni consulta casos |
| Cambio de identidad autenticada | No abre ClinicalScreen ni consulta casos |
| Paciente de otra clínica entregado al callback | No abre ClinicalScreen ni consulta casos |

El contador del repositorio comprueba que el bloqueo sucede antes de consultar casos. Las transiciones de identidad, clínica y rol se verifican en AuthViewModel antes de invocar el callback antiguo. Estas pruebas no recorren Supabase ni acreditan cambios de permisos efectivos en el servidor.

## Cobertura y brechas de jornada

| Tramo de T12 | Evidencia disponible | Pendiente |
| --- | --- | --- |
| Agenda → paciente → casos | Seis pruebas de contexto de esta entrega; pruebas existentes de captura/vínculo de Agenda | Recorrido integrado con documentos y atención clínica persistida |
| Guardado RCP y reapertura | Pruebas de recuperación y nota; ejecución nativa 47642947373 de la base con UI y cierre forzado | Reproducir el reporte concreto del teléfono, incluido acceso beta offline |
| Anestesia histórica | Prueba existente de solo lectura | Recorrido completo de captura/guardado/reapertura y cambio de caso |
| Indicaciones, seguimiento y entrega | Pruebas existentes de appointment_care | Demostrar continuidad con el alta del mismo caso, no solo registro operativo |
| Hospitalización | Frente #198 de Copilot | Parche compatible y revisado; guardar antes de probar recuperación |
| Caja y pagos | Frente #199 / piloto #189 | Entrega compatible, simulación e idempotencia; sin dinero real |
| Calculadoras/catálogo | Consolidación #213 | Hallazgos CodeRabbit de motor/tabla pendientes; no usar como candidata clínica |

La jornada completa de #202 sigue pendiente. Su ejecución debe identificar 20 consultas y 5 estancias ficticias, intercalar una urgencia, interrupción de red, cierre forzado, cambio de usuario, pagos simulados y cierre de caja. Por acción se debe registrar contexto, estado de guardado, operación estable cuando exista, resultado observado, duración, pulsaciones y capturas repetidas. Los tiempos y resultados deben proceder de ejecución, no de una tabla sembrada ni de bucles que llamen directamente repositorios.

Esta entrega no acredita esa jornada ni añade una segunda especificación de UX02, cuyo contrato corresponde al frente GPT-6. Tampoco acredita nueva prueba Android: conserva la evidencia nativa previa y amplía widgets de contexto.

## Coordinación

Codex mantiene la coordinación de `app.dart` y rutas por el encargo 7458063801. No se empujan cambios a #213 sin confirmar el relevo de integración. La recepción dejó señalado el reparto contradictorio entre 7459252707 y 7459261009 para motor/tabla, sin reasignar propietarios ni editar esos archivos. Al conciliar #210/#212 se debe conservar el enlace Agenda → paciente → casos y ejecutar estas pruebas.

Sin merge de PR, APK nueva/publicación, migraciones, cambios de permisos, main/producción ni maestro clínico v17.

## Validación de esta entrega

- `flutter analyze --no-pub` sin incidencias, Flutter 3.47.6.
- `flutter test --no-pub test/agenda_clinical_continuity_test.dart` — 6 aprobadas.
- Batería focal de contexto, recuperación RCP, nota/retorno, atención de citas y anestesia de solo lectura — 19 aprobadas en total, incluidas las 6 de contexto.
- `git diff --check` sin incidencias.
- No se repite la batería completa de 1608 pruebas ni se atribuye su resultado a este nuevo SHA. Esa evidencia pertenece a la base #205.

## Continuación: nota RCP y separación entre contextos

`test/resuscitation_note_scope_recovery_test.dart` agrega un recorrido sintético de widgets con `ClinicalDraftStore`, base Sembast en memoria y `TestCipher` simulado. Se escribe una nota en el campo real y se pulsa «Guardar borrador local» sin pulsar previamente un evento. Se comprueba el estado de guardado y se recrea el workspace cuatro veces, cambiando por separado usuario, clínica, paciente y caso.

Los contextos ajenos no muestran la nota ni pendientes del original. Salir de esos contextos vacíos no cambia la operación original almacenada. Al restaurar el contexto original reaparece la nota como pendiente. Solo «Sincronizar pendientes» invoca el callback remoto simulado, una vez y con la operación original. Tras confirmarse, la recreación y el índice de recuperación no ofrecen de nuevo la nota pendiente.

Esta prueba cubre recreación de widgets y almacenamiento simulado. No ejecuta Supabase, proceso Android, cifrado nativo, latencia real ni cambios de permisos efectivos. No reemplaza el resultado nativo previo ni la jornada pendiente de #202.

Validación de esta continuación con Flutter 3.47.6: nueva prueba de nota/ámbitos aprobada; batería focal ampliada a siete archivos (incluida recuperación offline) con **22 pruebas aprobadas**. Analyze sin incidencias y diff check limpio. Las 22 incluyen los casos anteriores; no se suman a las 19 como ejecuciones independientes.

## Ronda T12: fallo transitorio y confirmación incierta

Encargo 7461561317, recibido en 7463932554. `test/resuscitation_uncertain_sync_test.dart` parte de un evento capturado por UI. El primer intento explícito falla sin recibo simulado; el segundo registra un recibo simulado y pierde el acuse por timeout; el tercero confirma. La recreación conserva borrador, marca de intento e identificador. Los tres intentos mantienen operación y payload. Abrir otro caso no muestra ni envía ese pendiente; reabrir el original tampoco transmite automáticamente. Solo la confirmación vacía el almacenamiento/índice y deshabilita el envío al reabrir.

El conjunto de recibos simulado contiene una operación. Esto comprueba el contrato que espera el cliente, no la idempotencia real de SQL/Supabase. La brecha remota y la matriz preparada de 20 consultas/5 estancias se describen en [t12-jornada-plan-20261206.md](t12-jornada-plan-20261206.md). Ninguna fila de esa jornada figura como ejecutada integralmente.

### Hallazgo UX-RCP-SYNC-01: estado visual reemplazado después de confirmar

Durante esta prueba, la comprobación inicial de «Sincronizado con el expediente» falló. La inspección de los Text montados mostró «Borrador cifrado guardado» y «Pendientes: 0 · Confirmados en esta sesión: 1». La inspección del almacenamiento comprobó que el evento confirmado ya no era pendiente y el contador de envíos permaneció en tres después de reabrir.

Causa en `EmergencyWorkspace`: `save()` llama a `persist()` al quitar el evento confirmado y muestra el estado de sincronización antes de que ese guardado local termine. El callback asíncrono de `persist()` actualiza después el mismo estado con el mensaje local. No se observó pérdida ni reenvío en este caso; sí una ambigüedad entre confirmación remota y guardado local.

No se modificó la app para corregirlo: la ronda está limitada a pruebas e inventario. Se informa para una corrección acotada posterior que conserve el estado de confirmación o separe los estados local/remoto. La prueba de entrega exige los datos durables, contador de pendientes y ausencia de reenvíos; no fija como comportamiento deseado el mensaje ambiguo actual. La evidencia no permite dar este hallazgo por corregido.

Validación de esta ronda: Flutter 3.47.6, analyze sin incidencias; batería focal de ocho archivos con **23 pruebas aprobadas**. El primer intento de la prueba falló en la aserción del mensaje de sincronización y originó UX-RCP-SYNC-01, aún abierto. La prueba final verifica las garantías de persistencia/reintento, sin exigir ni normalizar ese mensaje ambiguo. Matriz comprobada con 20 IDs de consulta y 5 de estancia únicos, todos pendientes de ejecución integrada. Diff check limpio.
