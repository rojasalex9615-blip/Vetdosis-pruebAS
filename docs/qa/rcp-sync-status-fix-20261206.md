# UX-RCP-SYNC-01 — corrección del resultado de sincronización

Continuación autorizada por Ale en el chat, recepción #31 comentario 7464037956. Rama fix/rcp-sync-status-20261206, base #214 fac24b8. No modifica la rama de QA ni la candidata #217.

## Problema y cambio

Al retirar un evento confirmado, EmergencyWorkspace encolaba la actualización del borrador local. El estado de éxito remoto se mostraba antes de que esa escritura terminase, por lo que el callback del guardado local lo reemplazaba por «Borrador cifrado guardado».

La sincronización espera ahora la escritura local ya encolada antes de establecer su resultado final. Cuando termina correctamente, conserva «Sincronizado con el expediente. No quedan eventos pendientes locales». Si el callback remoto confirma pero falla la actualización local, informa «Confirmado en el expediente. No se pudo actualizar el borrador local; al reabrir podría aparecer de nuevo como pendiente».

No cambia payload, operación, cifrado, scope, contratos SQL, permisos ni el momento de confirmación del servidor. El resultado distingue la confirmación remota de la limpieza local. La idempotencia real de Supabase sigue siendo la brecha documentada en la matriz T12; un recibo simulado no la valida.

## Regresión reproducida

Las dos pruebas en resuscitation_uncertain_sync_test.dart fallaban antes de aplicar la corrección y pasan después.

- Fallo transitorio y confirmación incierta: conserva operación/payload y pendiente hasta confirmarse; el mensaje final de sincronización permanece después de completar la actualización local.
- Fallo local posterior a confirmación remota: cifrador simulado rechaza específicamente el snapshot vacío, dejando el pendiente durable anterior. La UI distingue la confirmación del fallo local. Mantiene «Reintentar guardado local» independientemente del texto mostrado. Un nuevo fallo de ese reintento conserva la confirmación remota y el botón; al resolverse el problema, el reintento vacía el pendiente sin volver a invocar el callback remoto. Reabrir después no recupera un pendiente ni genera otro envío.

Son pruebas de widgets con Sembast en memoria y callbacks/cifrador simulados. No acreditan una nueva prueba Android, respuesta real de red ni pérdida de acuse después de un commit en Supabase. No se genera ni publica otra APK en esta entrega.

Validación inicial: Flutter 3.47.6, analyze sin incidencias; las dos pruebas de regresión aprobadas después de reproducir ambos fallos con el código anterior. Batería completa local terminada: **1615 aprobadas y 1 omitida** en 4 min 39 s. El código y las pruebas corresponden a 25f3ef8; esta actualización solo registra el resultado documental. Sin integración, despliegue ni cambios de permisos.


## Revisión CodeRabbit y reintento local

CodeRabbit emitió COMMENTED con un hallazgo Minor: el mensaje nuevo dejaba de empezar por «Error», ocultando el botón local cuyo estado dependía de ese texto. Se reprodujo la ausencia del botón con la prueba ajustada antes de corregirla.

La disponibilidad del botón depende ahora de un indicador de fallo de escritura separado del mensaje. Los estados de persistencia posteriores a confirmación mantienen su contexto remoto durante el reintento; el éxito local conserva el resultado de sincronización y el fallo conserva el aviso y la acción local. No se requiere reabrir ni reenviar la operación confirmada para reintentar la limpieza.

Cinco pruebas focalizadas de sincronización, retorno y workspace aprobaron esta revisión, incluida una limpieza que falla dos veces y después se recupera con un solo envío remoto. Regresión completa de esta revisión terminada: **1615 aprobadas y 1 omitida**, 4 min 32 s. Analyze sin incidencias y diff check limpio. La batería del apartado anterior corresponde al primer cambio; ambas ejecuciones se distinguen del resultado actual.
