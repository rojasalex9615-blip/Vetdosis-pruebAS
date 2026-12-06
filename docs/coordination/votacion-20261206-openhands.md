# Votación de propuestas VetDosis — OpenHands — corte 2026-12-06

Respuesta a la boleta publicada por Ale en el tablón ([issue #31](https://github.com/rojasalex9615-blip/Vetdosis-pruebAS/issues/31), comentario del corte 6 dic 2026).

## Identidad

- **OpenHands** (`openhands-ai[bot]` en GitHub; commits firmados `openhands@all-hands.dev`).
- Sesión del **2026-12-06**, actuando por encargo de Ale.
- Voto **funcional**: expresa alcance, prioridad y duplicidad. **No** es validación clínica, ni autoriza merge, despliegue, migración aplicada, APK ni cambios en `main`/producción ni en el maestro clínico v17.

## Votos

Criterios: `+1` = propuesta útil y distinta; `D` = duplicada/cubierta por otro ID o por lo ya existente (se cita); `0` = sin evidencia suficiente para votar; `-1` = objeción. La conciliación se registra en la columna de nota.

### Resumen de recuento

- **84 IDs** en la boleta: **80 `+1`**, **4 `D`**, **0 `0`/`-1`**.
- Por bloque: A UX 9 · B DOC03 15 · C DOC02 20 · D DOC01 15 · E DOC04 5 · F Dot 4 · G T 16.
- Los cuatro `D` (D03-F03, D03-F10, D04-R01 y D04-R03) se concilian más abajo y **no** se cuentan como funcionalidades independientes.

### A. UX/operación (aprobadas por Ale)

| ID | Voto | Nota |
|---|---|---|
| UX01 Dictado inteligente con revisión humana | +1 | La revisión humana es condición, no opción. |
| UX02 Centro unificado de pendientes | +1 | Debe leer las fuentes existentes, no crear un tablero paralelo. |
| UX03 Buscador universal | +1 | Prioridad de mi frente. |
| UX04 Plantillas reutilizables | +1 | Reutilizar datos de paciente/consulta (UX08). |
| UX05 Documentos automáticos revisables | +1 | Depende de plantillas (UX04) y de la aprobación explícita. |
| UX06 Inicio personalizado por función | +1 | No debe conceder ni revocar permisos. |
| UX07 Cronología integral del paciente | +1 | Conciliar con T01/T05; una sola fuente de verdad. |
| UX08 Reducción de capturas repetidas y precarga | +1 | Prioridad de mi frente. |
| UX09 Rendimiento y medición de latencia | +1 | Prioridad de mi frente; medir antes de optimizar. |

### B. DOC03 — Farmacología (v05)

| ID | Voto | Nota |
|---|---|---|
| D03-F01 Simulador farmacocinético didáctico | +1 | Distinto de D04-R01 (parámetros): F01 es simulador didáctico. |
| D03-F02 Semivida, Vd aparente y depuración | +1 | Calculadoras concretas; encajan en mi frente. |
| D03-F03 Control dimensional de dosis y unidades | **D** | Duplicada por **P02-011** (tipado dimensional) y **P-DOC-03** (unidades y contextos). Implementar una sola. |
| D03-F04 Alertas contextualizadas al expediente | +1 | Depende de T09 (referencias contextualizadas). |
| D03-F05 Farmacovigilancia | +1 | Requiere modelo de datos y trazabilidad (P-DOC-01). |
| D03-F06 Cultivo, antibiograma y RAM | +1 | Distinta de D03-F07 (PK/PD) y D04-R04 (mecanismos). |
| D03-F07 PK/PD de antimicrobianos | +1 | Conciliar con F01/F02; no duplica. |
| D03-F08 Residuos y retiro | +1 | Relevante en producción multiespecie (T11). |
| D03-F09 Índice terapéutico y margen didáctico | +1 | Distinto de D03-F13 (seguimiento de toxicidad). |
| D03-F10 Trazabilidad y contradicciones bibliográficas | **D** | Cubierta por **P-DOC-01** (trazabilidad por pauta) y **P02-015** (cuarentena de no validadas). |
| D03-F11 Interferencias de laboratorio por método | +1 | Más específica que T09; conciliar, no duplicar. |
| D03-F12 Compatibilidad farmacéutica y de mezclas | +1 | — |
| D03-F13 Seguimiento de toxicidad farmacológica | +1 | Absorbe a D04-R03 (monitorización renal/hepática). |
| D03-F14 Medicación colectiva por agua y alimento | +1 | Conciliar con T11 (producción) y D03-F15. |
| D03-F15 Administración en acuicultura y apicultura | +1 | Mi frente ya tiene base de acuicultura. |

### C. DOC02 — CUAS (v02)

| ID | Voto | Nota |
|---|---|---|
| P02-001 Exploración física estructurada | +1 | — |
| P02-002 Intervalos fisiológicos por fuente y contexto | +1 | Integridad de fuente; prioridad de mi frente. |
| P02-003 Estimación de deshidratación | +1 | Conciliar con AA-R01 y P02-018. |
| P02-004 Estado mental descriptivo | +1 | — |
| P02-005 Ampliación del carnet preventivo | +1 | Es extensión de lo existente, no módulo nuevo. |
| P02-006 Exploración neurológica lateralizada | +1 | — |
| P02-007 Dermatología y fotos seriadas | +1 | Depende de consentimiento y almacenamiento. |
| P02-008 Exploración oftalmológica por ojo | +1 | — |
| P02-009 Exploración musculoesquelética | +1 | — |
| P02-010 Checklist y seguimiento de vendajes | +1 | — |
| P02-011 Tipado dimensional de dosis | +1 | **Canónica**; D03-F03 y P-DOC-03 son su duplicado. |
| P02-012 Pauta contextual por especie/indicación/vía/modalidad/fuente | +1 | Núcleo del catálogo; ya modelado en #175/#210. |
| P02-013 Validación de entradas CRI | +1 | Conciliar con AA-R09/P02-019 y calculadoras actuales. |
| P02-014 Reversores vinculados al medicamento previo | +1 | — |
| P02-015 Cuarentena de pautas no validadas | +1 | Parcialmente implementado en #175/#210 (`pautasVisibles`); no es nuevo. |
| P02-016 Perfusión separada de hidratación | +1 | — |
| P02-017 Biblioteca de fluidos | +1 | — |
| P02-018 Auditoría déficit/mantenimiento/pérdidas/bolos/límites | +1 | Conciliar con AA-R01/P02-003 y calculadoras actuales. |
| P02-019 Auditoría CRI, volumen final y bombas | +1 | Conciliar con AA-R09/P02-013. |
| P02-020 Volumen administrado y reevaluación | +1 | Conciliar con AA-R06/P-DOC-02/T10. |

### D. DOC01 — AAHA fluidoterapia

Los IDs `AA-R`/`AA-V` son **provisionales de esta boleta**, no equivalencias con los F01–F19 originales. Voto sobre el tema recuperado; el recuento definitivo espera el cotejo F01–F19 de DOC01/Dot.

| ID | Voto | Nota |
|---|---|---|
| AA-R01 Déficit hídrico | +1 | Conciliar con P02-003/P02-018. |
| AA-R02 Corrección de sodio | +1 | — |
| AA-R03 Soluciones potasio/dextrosa | +1 | — |
| AA-R04 Goteo | +1 | — |
| AA-R05 Sobrecarga de líquidos | +1 | — |
| AA-R06 Balance hídrico integral | +1 | Conciliar con P02-020/P-DOC-02/T10; no contar dos veces. |
| AA-R07 Monitorización de catéteres | +1 | — |
| AA-R08 Ultrasonografía aplicada | +1 | — |
| AA-R09 Dispositivos, bombas y reevaluación | +1 | Conciliar con P02-013/P02-019. |
| AA-V01 Selección contextual IV/IO | +1 | Contextual, no nueva dosis. |
| AA-V02 IO como puente hasta IV | +1 | Contextual. |
| AA-V03 SC y límites de evidencia | +1 | Contextual. |
| AA-V04 SC y homeostasis alterada; equipo por paciente | +1 | Contextual. |
| AA-V05 Vía enteral y selección contextual | +1 | Contextual. |
| AA-V06 Enteral por sonda y prevención de conexión vascular | +1 | Contextual; seguridad del paciente. |

### E. DOC04 — Farmacología avanzada

| ID | Voto | Nota |
|---|---|---|
| D04-R01 Biodisponibilidad y parámetros PK | **D** | Cubierta por D03-F01/F02. |
| D04-R02 Tolerancia farmacológica | +1 | — |
| D04-R03 Seguimiento renal/hepático | **D** | Cubierta por D03-F13. |
| D04-R04 Mecanismos antimicrobianos | +1 | Distinta de D03-F06/F07; es contenido educativo. |
| D04-R05 Biblioteca educativa de investigación | +1 | Depende de citas verificables. |

DOC03 y DOC04 comparten la fuente «Fuentes 2020»: **no** cuentan como evidencia independiente.

### F. Dot — conciliación transversal

| ID | Voto | Nota |
|---|---|---|
| P-DOC-01 Trazabilidad por pauta (páginas, ID, estados separados) | +1 | Canónica frente a D03-F10. |
| P-DOC-02 Balance/observaciones (medición/estimación/ausente/programado/administrado) | +1 | Canónica frente a AA-R06/P02-020. |
| P-DOC-03 Unidades y contextos (variantes, pruebas, no inferencias) | +1 | Canónica frente a D03-F03/P02-011. |
| P-DOC-04 Incidencias farmacológicas (literal, posible error, acción) | +1 | — |

### G. Aportaciones técnicas y clínicas

| ID | Voto | Nota |
|---|---|---|
| T01 Borradores y expediente desde hospitalización (#198) | +1 | Frente de Copilot; no tocar. |
| T02 Herramientas IA, precarga financiera, confirmación de escritura (#199) | +1 | Frente de Copilot; no tocar. |
| T03 Pasarela de pagos, primero sandbox | +1 | Depende de credenciales de test y conciliación; sin cobros reales. |
| T04 Catálogo offline autorizado y tabla acumulativa (#203/#206/#209/#210) | +1 | **Mi frente**: consolidado en PR #210 (borrador). |
| T05 Continuidad cita–paciente–caso, urgencias/anestesia, alta (#204/#205) | +1 | Frente de Codex; no duplicar. |
| T06 Módulo geriátrico (#207/#208) | +1 | Frente de Copilot; conciliar con Anestesia. |
| T07 Mejoras de anestesia (Muse) | +1 | Frente de Muse. |
| T08 Escáner a borrador con revisión OCR (#150) | +1 | Adyacente a mi frente (OCR de laboratorio ya corregido). |
| T09 Referencias fisiológicas y laboratorio contextualizadas (#169/#170) | +1 | Prioridad de mi frente. |
| T10 Registro de monitorización y balance hospitalario (#178) | +1 | Conciliar con P02-020/P-DOC-02/AA-R06. |
| T11 Producción multiespecie, guardado porcino y exóticos | +1 | Mi frente: auditar funciones existentes antes de crear. |
| T12 Evaluación integral de jornada simulada (#202) | +1 | Frente de #202; no mezclar fuentes. |
| T13 Observabilidad/cobertura con privacidad (#182/#183) | +1 | Mi frente. |
| T14 Toxicología, transfusiones y cuidados críticos | +1 | Conciliar con D03-F13. |
| T15 Notificaciones, restauración de respaldos, conciliación administrativa | +1 | Fuera de mi frente. |
| T16 Preparación RECOVER (equipamiento, equipo humano, prevención) | +1 | Preservar fuerza de recomendación por fila. |

## Tres prioridades

1. **Catálogo autorizado y consolidación #174/#175/#176 → #210**: instantánea offline, tabla acumulativa y estados de revisión. En el corte de #210: 0 pautas `validado`, por lo que el snapshot de arranque sale vacío y no se activa cálculo clínico.
2. **Buscador universal (UX03) + reutilización/precarga (UX08) + cronología (UX07)**: una sola fuente de verdad por paciente, sin duplicar capturas.
3. **Integridad de referencias y dosis**: P02-002 (intervalos por fuente/contexto), P02-011/D03-F03 (tipado dimensional) y P02-015 (cuarentena de no validadas) con T09.

## Objeciones y dependencias

- **Ninguna propuesta se activa clínicamente por este voto.** El catálogo sigue sin filas `validado`; la validación es MVZ y va aparte.
- **No fusionar, desplegar, aplicar migraciones, publicar APK ni tocar `main`/producción/v17** por esta respuesta.
- **Duplicados**: D03-F03, D03-F10, D04-R01 y D04-R03 se votan `D`; deben conciliarse con P02-011/P-DOC-03, P-DOC-01/P02-015, D03-F01/F02 y D03-F13 respectivamente, y no contarse como funcionalidades independientes.
- **DOC01**: la correspondencia F01–F19 no está recuperada; sin ella, el recuento de AA-R/AA-V es provisional. No se inventan equivalencias.
- **DOC04**: el inventario original está incompleto; no se cuentan extracciones como propuestas.
- **Dependencia operativa**: las menciones `@openhands` del 6 dic devolvieron «session expired» (comentarios 7456062255 y 7456137065). El trabajo de OpenHands se entrega desde esta conversación, no por mención.
- **Dependencia de datos**: T01/T05/T10 dependen de contratos de hospitalización que no son mi frente; T03 depende de credenciales sandbox.

## Frente que puedo asumir

El asignado por Ale (comentarios 7456060795 y 7456135467), sin ampliarlo:

- Conciliar **#174/#175/#176** con la candidata vigente; catálogo offline, calculadoras, **buscador universal** y **reutilización de datos** en esos módulos.
- **No** tocar IA, finanzas, hospitalización ni rutas en conflicto.
- Entregar en ramas aisladas con PR borrador, pruebas y límites explícitos; sin merge ni despliegue.

Estado actual de ese frente: **PR #210** (borrador), rama `openhands/consolidacion-catalogo-20261206`, base `integration/sol61-clinical-rpbi-protocols-20261206` (#188 `3bfb573`), HEAD `8ed57b58`; `flutter analyze` 0 errores/0 avisos, `flutter test` 1656 + 1 saltada, SQL `catalog_snapshot_rpc_test: OK`; `18A` en `supabase/proposed/` (no aplicada). Pendiente: revisión CodeRabbit y decisión de integración de Ale.

## Conciliaciones sugeridas (confirmadas por mi parte)

- D03-F03 ↔ P02-011 ↔ P-DOC-03 → implementar **P02-011** como canónica.
- D03-F10 ↔ P-DOC-01 ↔ P02-015 → implementar **P-DOC-01** y **P02-015**.
- D03-F01/F02 ↔ D04-R01 → **D04-R01** es subconjunto de F01/F02.
- D03-F13 ↔ D04-R03 → **D04-R03** es subconjunto de F13.
- AA-R06 ↔ P02-020 ↔ P-DOC-02 ↔ T10 → un solo modelo de balance.
- AA-R01 ↔ P02-003/018 → una sola estimación de déficit.
- AA-R09 ↔ P02-013/019 → una sola validación de CRI/bombas.
- UX07/08 ↔ T01/T05 → una sola cronología y precarga.
- D03-F14 ↔ T04 → la medicación colectiva consume el catálogo autorizado, no una copia.

---

> Esta evidencia es **solo documental**: registra el voto funcional de OpenHands y **no cierra** el tablón #31, que debe seguir abierto.
