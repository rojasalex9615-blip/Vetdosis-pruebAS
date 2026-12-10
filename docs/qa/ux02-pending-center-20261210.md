# UX02 — Centro unificado de pendientes y conexión hospitalaria

Responsable: Codex (frente 6.1 Sol en #31). PR borrador:
https://github.com/rojasalex9615-blip/Vetdosis-pruebAS/pull/253

Base: #252 `cdedec328ddc4212191c1de5e2960e43a8366be9`.
Rama propia: `feat/ux02-pending-center-20261210`. Implementado para revisión;
no fusionado, desplegado ni probado en teléfono.

## Entrada y fuentes

Menú lateral → Centro de pendientes. Verifica identidad, clínica, rol y membresía
local vigente (24 h). Filtros horizontales por estado/apartado y búsqueda por
paciente/caso/episodio/estancia. Las respuestas tardías y los datos visibles se
invalidan al cambiar de contexto, caducar el acceso o suspender la app. Al volver
del segundo plano se consulta otra vez. Cada fuente falla por separado: un error
no se convierte en cero pendientes. Actualizar solo vuelve a leer.

| Fuente existente | Proyección / continuación |
|---|---|
| `SyncStore.queue(SyncScope)` | pending/retry → pendiente; conflict → conflicto; blocked → revisión. Sin payload ni destinos inventados. |
| Índice RCP cifrado | Sin intento → local; attempted → confirmación incierta. Paciente/caso/episodio originales; abre urgencias o recuperación local sin conexión. |
| RPBI/protocolos | Scopes fijos originales; usuario/clínica, rol clínico, módulo autorizado y repositorio disponible. Excluye el área personal. |
| Tareas de OperationsRepository | Exige `sections.tasks == true` y ruta autorizada. Excluye completadas; sin conexión informa consulta incompleta. |
| Hospitalización local | `HospitalDraftStore` sobre el mismo `ClinicalDraftStore`. Scope original usuario/clínica/paciente/estancia/tipo. Local, incierto o revisión para legado sin operación. Confirmados excluidos. Abre exclusivamente paciente/estancia, con permisos existentes. |

Los borradores pertenecen al dispositivo donde se crearon. No se crea otra cola,
catálogo, tabla ni copia de payload. Se amplía el índice cifrado existente con la
familia hospital; la entrada y el payload se guardan/eliminan transaccionalmente.
Cada lectura valida de nuevo el scope del índice. No hay nombres/estancias en un
índice sin cifrar. Los scopes antiguos conocidos se incorporan al cargarlos; no
se afirma descubrir borradores legacy desconocidos a partir de claves hash.

Si el almacén hospitalario no está disponible (p. ej., plataforma sin el cifrador
Android conectado), la pantalla indica que no consulta esa fuente. Sin conexión
puede verse la referencia local; continuar requiere reconectar y revisar la hoja.
Una estancia ausente de la hoja no se presenta como ingreso activo ni se recrea.

## Conexión del frente GLM

Se tomó como referencia #250 `63d1a3395a6527c28a96db41283313de296e318c`:
se reutiliza su `HospitalDraftStore` y contrato de controlador, conciliados sobre
la candidata actual sin fusionar la rama antigua completa ni editarla. Se añaden
listado por contexto, escritura serial y estado verificable de los intentos.

`HospitalScreen` recibe el almacén existente de Android y lo pasa a los tres
formularios de cuidados: alimentación, revisión de catéter y cambio de equipo.
No se crean nuevos autoguardados para peso/alta; el lector reconoce esos tipos
si ya existen en el almacén. Los datos restaurados nunca se dan por revisados.

- Debounce con snapshot inmutable; al salir se espera el guardado cifrado. Si
  falla, el formulario permanece abierto con la edición. El cierre forzado de
  ruta intenta vaciar el último snapshot sin leer controladores ya destruidos.
- Al suspender se vacía lo pendiente y se oculta el formulario. Cambio de sesión
  impide restaurar datos tardíos o enviar desde un contexto anterior.
- Antes del RPC se persiste la operación y huella del payload. Un intento idéntico
  conserva su identidad tras reabrir; la revisión profesional sigue siendo obligatoria.
- Confirmación positiva: se guarda recibo cifrado y se limpia el borrador detrás
  de las escrituras previas. Un fallo de limpieza deja recibo confirmado, que el
  centro excluye; finalizar esa limpieza no vuelve a llamar al servidor.
- Borradores antiguos sin estado de envío se marcan para revisión de la hoja.

La prueba del cajón detectó y corrigió un defecto del primer incremento UX02:
el contexto del drawer dejaba de ser válido al cerrarlo. Ahora se cierra con el
Scaffold y se usa el contexto estable del armazón para continuar.

## Evidencia

SDK Flutter 3.47.6 / Dart 3.13.5 (CI fijada). Datos sintéticos, sin backend real.

- Primera suite UX02: 1828 aprobadas / 1 omitida en `239759f`; 22 focales después.
- Conexión hospitalaria: **47 focales aprobadas / 1 omitida**, incluidas cifrado,
  scopes, concurrencia, última edición, recuperación tardía, idempotencia,
  limpieza fallida, navegación real a estancia y formularios sin cambios perdidos.
- Suite completa del incremento hospitalario: **1849 aprobadas / 1 omitida /
  0 fallos**, 10 min 50 s. Incluye la prueba adicional de indexado concurrente.
- Análisis de los archivos afectados y pruebas: **sin incidencias**.
- `git diff --check` limpio.

Logs locales: `/workspace/work/connect-full-tests.log`,
`/workspace/work/hospital-tests.log`, `/workspace/work/connect-analyze.log`.
La omitida depende de la zona horaria America/New_York, no es fallo de la conexión.
No hay prueba física de Android Keystore ni garantía probada ante corte eléctrico
justo durante una escritura. No se declara validación clínica ni CI remota verde.

## Coordinación y límites

Sin SQL, migración remota, cambio de permisos, elegibilidad clínica, main,
producción o v17. No hay merge, despliegue, pagos reales ni publicación de APK.
Los estados de transmisión en curso que SyncStore no expone no se inventan.
Otros formularios transitorios permanecen en sus módulos.

Una recepción paralela de UX02 (#31 7593632453) fue pausada por Ale en 7594138201;
sus cambios locales se conservan. No integrar dos centros. GitHub falló inicialmente
con HTTP 500/GraphQL, luego se recuperó y permitió crear #253.

Siguiente: revisión de coordinación/CodeRabbit y conciliación con #250; después
integración controlada y prueba nativa. No cerrar #31/#202 automáticamente.
