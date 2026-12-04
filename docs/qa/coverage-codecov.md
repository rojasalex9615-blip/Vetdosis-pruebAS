# Cobertura Flutter y Codecov

El workflow `Validación segura de integración VetDosis` ejecuta la suite completa
con `flutter test --coverage --timeout 5m`. El reporte LCOV
`coverage/lcov.info` se conserva como artefacto `flutter-coverage-lcov` durante
14 días, incluso si las pruebas fallan después de generar el archivo.

El envío a Codecov usa una versión fijada de `codecov/codecov-action` y solo se
intenta cuando existe el secreto `CODECOV_TOKEN`, la suite no ha fallado y el
evento no es un pull request desde un fork. El workflow solo concede
`contents: read`; no necesita permisos adicionales de escritura de GitHub.
Sin secreto, el artefacto se conserva y el envío se omite.

## Configuración privada

1. Autoriza/añade `rojasalex9615-blip/Vetdosis-pruebAS` en Codecov.
2. Obtén el token de carga del repositorio en Codecov y guárdalo en GitHub como
   secreto del repositorio llamado `CODECOV_TOKEN`. No lo agregues al código,
   a `vars`, a logs ni a artefactos.
3. La primera carga desde un pull request de fork se omite deliberadamente:
   GitHub no entrega secretos a esos eventos. La carga puede ejecutarse desde
   una rama del mismo repositorio o mediante `workflow_dispatch` cuando el
   secreto esté disponible.

Codecov [requiere token para cargas en repositorios privados](https://docs.codecov.com/docs/codecov-tokens).
Si el servicio no está configurado o falla la carga, CI no falla por Codecov
(`fail_ci_if_error: false`); descarga el artefacto de Actions para inspeccionar
el LCOV. La acción de Codecov está fijada al commit verificado de la versión
v7.1.1.

## Lectura y límites

Este flujo produce cobertura de ejecución de pruebas; no establece una línea
base ni un umbral bloqueante. Una línea cubierta indica que se ejecutó, no que
la decisión o el resultado sean clínicamente correctos, seguros o validados por
un profesional. No se modifican cálculos ni reglas clínicas.

Inventario de pruebas existente al revisar este cambio:

| Área | Pruebas encontradas | Límite observado |
| --- | --- | --- |
| Cálculos | `calculation_test.dart`, `calculator_family_test.dart`, `dose_test.dart`, `fluid_plan_test.dart`, `fluid_panel_test.dart` | Miden comportamientos de prueba, no validación de referencias o práctica clínica. |
| Navegación | `section_navigation_test.dart`, `module_navigation_dashboard_test.dart`, `calculation_menu_test.dart` | Cubren rutas/contratos de navegación cubiertos por esos casos. |
| Urgencias | `hospital_test.dart`, `hospital_resolution_test.dart` | Incluyen estados de urgencia/escalación de tareas hospitalarias; no equivalen a validar protocolos de medicina de urgencias. |
| Anestesia | No se encontró una suite dedicada a protocolos o cálculos anestésicos. | Las menciones de anestesia en pantallas/documentación o pruebas genéricas de formatos no constituyen validación clínica anestésica. |

El porcentaje por área deberá revisarse en el reporte LCOV/Codecov después de
ejecutar este workflow. La falta de pruebas dedicadas es una brecha de cobertura
técnica a evaluar por separado, no evidencia clínica ni permiso para crear
umbrales de aprobación.
