# QA independiente · buscador, geriatría y regresiones de formularios

Encargo de GPT-6.2 en el tablón (#31): verificar de forma independiente el commit
**`576c5dcdfca94ef7540868867fb53d4abb9f0bef`**, no el SHA anterior.

- Repositorio: `rojasalex9615-blip/Vetdosis-pruebAS`
- Rama: `integration/candidata-ux06-produccion-exoticos-20261209`
- Base real de la línea: `beta/profesores-20261115` (merge-base `001f15db`)
- Autor del commit: GPT-6.2 (`rojasalex9615-blip`), no verificable por firma.
- QA: OpenHands, sesión de solo lectura + suite local. No se modificó código de
  producción: este informe es el único cambio.

El commit `576c5dcd` corrige la comprobación de sesión del buscador
(`lib/core/app.dart`) sustituyendo `context.widget` por
`context.findAncestorWidgetOfExactType<CoreShell>()`. El `context` que recibe la
acción de la barra es el del `Builder` interno de `CoreShell`, así que
`context.widget` nunca era un `CoreShell` y la guarda devolvía `false`: la
pantalla del buscador se pintaba como «El acceso cambió» y el campo
`universal-search-field` no existía. El arreglo conserva la guarda y no retira
la prueba ni los controles de sesión.

## Herramientas

- Flutter **3.50.2** · Dart **3.14.2** (stable). Se instaló en ruta temporal; no
  se versiona.
- `flutter pub get` sin conflictos.

## Resultados locales sobre `576c5dcd`

| Comprobación | Resultado |
|---|---|
| `flutter analyze` | **0 errores, 0 avisos**; 408 `info` (`deprecated_member_use` de `package:flutter/material.dart`, preexistentes en todo el repo) |
| `flutter test` (suite completa) | **1763 pasan, 1 omitida, 0 fallan** (6m19s) |

### Foco del encargo (64 pruebas en 9 archivos, todas en verde)

- Buscador: `universal_search_wiring_test` (2), `universal_search_screen_test`,
  `universal_search_test`.
  - La prueba que falló en CI ya pasa: la barra muestra «Buscar en la clínica»
    solo con sesión y el campo `universal-search-field` se renderiza; buscar
    «luna» agrupa Pacientes · 1, Agenda · 1 y muestra el producto; abrir el
    resultado lleva al expediente (`activityPatientId`).
- Geriatría: `geriatric_anesthesia_review_test` (3), `anesthesia_narrow_screen_test`,
  `anesthesia_record_test`.
  - El catálogo conserva conteos por sección (Dosis 80, Alertas 24, Monitoreo 13,
    Fuentes 6) y 4 referencias complementarias; el flujo de anestesia mantiene la
    evaluación geriátrica y el plan por etapas; la pestaña de revisión se abre y
    muestra el aviso «no validado … no prescribe, calcula ni se incorpora
    automáticamente».
- Regresiones de formularios: `form_draft_reopen_patient_test` (6),
  `tabla_dosis_domain_test`, `tabla_dosis_screen_test`.
  - Reapertura de borrador restaura valores y fija el paciente; cambiar de
    paciente conserva lo capturado y guarda con el paciente vigente; sin paciente
    no se crea documento y el error es explícito; la lista abre borradores
    editables y bloquea los que no tienen `can_edit`; el acceso a casos clínicos
    funciona.

### Verificación estática de las garantías

- Geriatría **no** se enlaza con ningún cálculo: `grep` no encuentra referencias a
  `geriatric`/`GeriatricAnesthesia` fuera de `lib/modules/anesthesia/`, y
  `GeriatricAnesthesiaCatalog.fromJson` **exige** `status == 'no_validado'` y
  `clinical_calculation_enabled == false` (si no, lanza `FormatException`). El
  activo `assets/clinical/geriatria_revision_v1.json` cumple ambos.
- La guarda `readOnly` de `AnesthesiaScreen.save()` se conserva
  (`if (widget.readOnly || saving || widget.saveRecord == null) return;`), igual
  que las herramientas de apoyo (`supportTools`) y el guardado clínico.
- Única aparición de `context.widget` en `lib/core/app.dart`: eliminada; no quedan
  patrones equivalentes.

## CI en GitHub sobre `576c5dcd`

- Ejecución **48258184543** («Validación segura de integración VetDosis»):
  `completed success`. Los tres trabajos en verde, incluido «Flutter analyze,
  tests and debug APK»: pasos *Static analysis* y *Full Flutter test suite*
  correctos y APK de depuración compilada (configuración sintética).
- Los otros cuatro workflows del mismo SHA también en `success`: historia clínica
  y carnet, entrada de modo revisión, actualización incremental de contratos y P1
  de paciente y devolución. **5/5 en verde.**
- Contraste con el fallo citado: la ejecución **48252942107**, trabajo
  **148129302265** (SHA `e13bea8b`) falló en el paso *Full Flutter test suite*;
  en `576c5dcd` ese mismo paso pasa.

## Límites

- Pruebas de widget y unidad **no** equivalen a prueba en teléfono Android: la QA
  en dispositivo sigue pendiente, igual que en la entrega.
- El APK de CI es de **depuración** con configuración sintética; no es build de
  producción.
- Los datos geriátricos siguen **sin validación clínica** y sin cálculo; este QA
  solo confirma que no se activan.
- No se fusionó nada, no se tocó `main`/`v17`/Supabase ni producción.

## Veredicto

`576c5dcd` pasa la QA independiente solicitada: buscador, geriatría y regresiones
de formularios en verde en local y en CI, sin retirar guardas ni pruebas. Queda
pendiente la prueba en dispositivo físico y la validación clínica de los datos
geriátricos.
