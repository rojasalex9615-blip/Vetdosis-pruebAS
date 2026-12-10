# UX02 — Centro unificado de pendientes

Responsable de esta entrega: Codex (frente asignado a 6.1 Sol en #31).
Encargo: #31, comentarios 7468843043, 7547072499 y 7573871149.
Base verificada: candidata sucesora #252, `cdedec328ddc4212191c1de5e2960e43a8366be9`.
Rama propia: `feat/ux02-pending-center-20261210`. Estado: implementación para revisión;
no integrada, desplegada ni probada en teléfono.

## Entrada y comportamiento

Menú lateral → Centro de pendientes. Disponible con sesión activa. Cada consulta
verifica la identidad/clínica/rol y la pertenencia guardada, con el mismo límite de
24 horas de la recuperación local existente. No amplía el acceso sin conexión.

La pantalla tiene filtros horizontales por estado/apartado y búsqueda de título,
paciente, caso o episodio. La clínica queda fija a la sesión de apertura. Las
respuestas tardías se descartan después de cambiar de identidad, rol, clínica,
área, preferencias/permisos de módulo, conexión o suspender la app. Al volver del
segundo plano se consulta de nuevo; al caducar la membresía se ocultan los datos.

Cada fuente falla por separado: un error no se interpreta como cero pendientes.
Actualizar vuelve a leer las fuentes originales; no sincroniza ni reenvía.

## Fuentes originales reutilizadas

| Fuente | Lectura | Estados mostrados / continuación |
|---|---|---|
| Cola existente | `AuthViewModel.syncStore.queue(SyncScope)` | pending/retry → pendiente de sincronizar; conflict → conflicto; blocked → revisión. Sin exponer payload ni inventar destinos para adaptadores desconocidos. |
| RCP | `ClinicalDraftStore.pendingResuscitations(user, clinic)` | Evento sin intento → local; attempted → confirmación incierta. Conserva paciente/caso/episodio y operation_id. No interpreta el intento como confirmación. |
| RPBI/protocolos | `ClinicalDraftStore.load` de los scopes fijos originales | No crea índice adicional. Respeta usuario/clínica, rol clínico, módulo visible y disponibilidad del repositorio; excluye área personal. |
| Tareas del equipo | `OperationsRepository.dashboard(clinic)` | Exige `sections.tasks == true`, además de la ruta autorizada. Excluye completed_at no nulo. Sin conexión informa consulta incompleta. |

Abrir RCP en línea entra al flujo existente del paciente, donde se selecciona el
caso/episodio explícitamente: no abre otro caso por inferencia. Sin conexión abre
la recuperación RCP existente. RPBI/protocolos y tareas abren su apartado. No se
reenvía, elimina, confirma ni completa nada desde este centro.

## Límites y dependencia de hospitalización

Es una proyección desechable, no otra cola, tabla, catálogo ni almacén. No hay
SQL, migraciones remotas, cambios de permisos, main, producción o v17. No cambia
la elegibilidad clínica ni publica APK. No conserva copias de pendientes en disco.
La lectura RCP usa el índice cifrado ya existente, incluido su backfill original.

No muestra como pendientes los cálculos locales de Producción que ya están
guardados: no son operaciones de sincronización. No enumera formularios
transitorios ni inventa estados de transmisión en curso: SyncStore solo expone
pending/retry/conflict/blocked. Los registros confirmados desaparecen según la
fuente original; el centro no genera historial paralelo de confirmaciones.

**Hospitalización:** #250, frente GLM, todavía modifica su recuperación/controlador.
Esta entrega no edita sus archivos ni crea otro HospitalDraftStore. Cuando ese
contrato tenga un listado seguro por usuario/clínica/estancia y se incorpore a la
candidata, se agrega un PendingSource que lo lea. Mientras tanto sus borradores
se revisan en Hospitalización. Otros borradores siguen en sus pantallas de origen.

Enganche compartido: `lib/core/app.dart`, exclusivamente imports, método de
apertura y entrada en el cajón. Se entrega en rama propia para revisión conjunta;
no se escribe en ramas de otros responsables ni se fusiona la candidata.

## Verificación

- Flutter local 3.47.6, Dart 3.13.5, el SDK fijado por CI.
- 21 pruebas focales/regresión pasaron antes de la búsqueda por contexto:
  fuentes, caducidad/aislamiento, navegación desde cajón, respuestas tardías,
  suspensión/reanudación, RCP, recuperación cifrada, sincronización y buscador.
- Suite general sobre el código funcional `239759f59f87b6a5923b0b5dde3f901f8eebec4d`:
  **1828 aprobadas / 1 omitida / 0 fallos**, 10 min 40 s. La prueba de búsqueda
  añadida durante esa ejecución se valida además en la corrida focal final.
- Análisis final de módulo, enganche y cinco archivos de pruebas: sin incidencias.
- Ajuste posterior: aviso explícito de que hospitalización se revisa en su apartado,
  con comprobación focal adicional. No modifica guardado ni sincronización.
- Corrida focal final: **22 aprobadas / 0 fallos**, 23 s. Incluye búsqueda de
  paciente/caso (sin recargar ni alterar la fuente), aviso hospitalario, apertura
  desde el cajón y las regresiones RCP/sincronización/cifrado/buscador.
- `git diff --check`: limpio. Logs locales: `/workspace/work/full-tests.log`,
  `/workspace/work/final-focused-tests.log`, `/workspace/work/analyze-final.log`.
- Falta prueba nativa/dispositivo y revisión independiente. Un test de Flutter no
  acredita la recuperación Android Keystore en un teléfono ni validación clínica.

Siguiente: revisión del enganche por coordinación y CodeRabbit; adapter hospital
cuando se estabilice #250. No cerrar #31/#202 automáticamente.

## Conciliación y entrega remota

La rama está publicada y el **PR borrador #253** ya existe:
https://github.com/rojasalex9615-blip/Vetdosis-pruebAS/pull/253

Los primeros intentos fallaron: GraphQL devolvió `Something went wrong while
executing your query`, REST HTTP 500 con cuerpo vacío y la herramienta conectada
un error interno. Después GitHub se recuperó y permitió crear #253. Se verificaron
el PR y la rama remota. No se presenta el borrador como integración ni revisión
aprobada. CI debe consultarse en #253; los resultados anteriores son locales.

Durante esta ejecución otra sesión recibió UX02 (#31, 7593632453). La novedad
posterior 7594138201 aclara que Ale le indicó pausar UX02 porque se ejecuta en
otro chat. Esta entrega continúa; sus cambios locales incompletos se conservan,
no se integran dos centros. La otra rama anunciada no estaba publicada al cotejo.
