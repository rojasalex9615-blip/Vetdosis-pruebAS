# Revisión técnica de Cálculos — Sol 6.1

Encargo transmitido por Ale desde 6.2: Cálculos, unidades, navegación y seguridad
de las pautas. Base exacta: #256 `77622d01c32daac02c13d76231459afe38777163`.
PR borrador: https://github.com/rojasalex9615-blip/Vetdosis-pruebAS/pull/260

Rama propia: `audit/calculos-unidades-seguridad-20261210`. No se edita #256,
#258 ni otras ramas. La conexión hospitalaria es una entrega separada: #253
`5a1a266985d7de1848ed04d233e811db5e4a11ad`, con 1849 pruebas / 1 omitida.

## Hallazgos y cambios

| Prioridad | Evidencia reproducida | Resultado del parche |
|---|---|---|
| P0 | `calcularDosisFarmacologica` y el RPC tomaban todo `base_calculo=masa` como mg. El asset contiene rangos numéricos literales en UI/kg, mmol/kg, g/kg, µg/kg y ng/kg sin esa conversión. También había cantidades con máximos/modalidades no representados por el modelo. | Se exige compatibilidad con el contrato canónico mg/kg o mL/kg y una cantidad/rango literal simple. Lo demás sigue visible para consulta, sin cálculo automático ni conversión inventada. Flutter y el SQL candidato usan la misma regla. |
| P1 | Dos bandas inclusivas de 2–10 kg → 1 mL y 10–20 kg → 2 mL calculaban 1 mL para 10 kg por el orden de las filas. También ocurría con intervalos superpuestos. | Si las bandas que contienen el peso declaran cantidades distintas se rechaza la elección automática. Repeticiones equivalentes se toleran. No cambia la inclusividad, no interpola ni elige la dosis menor/mayor. |
| P1 | «1 g por 0,125 L» se normalizaba como 125 L: diferencia de factor 1000. | Los denominadores con cero inicial conservan su fracción decimal; punto y coma se prueban. Un denominador cero deja el esquema sin cálculo. |
| P2 | Operaciones de dosis rechazaba 3,0 o 3.0 individuos porque miraba el denominador interno de la fracción exacta. | Comprueba divisibilidad del numerador. Acepta 3,0/3.0 y sigue rechazando 3,5. No introduce peso en una pauta por individuo. |

Se eliminó además la corrección silenciosa de un rango invertido al calcular:
el dominio ya lo rechaza antes de la operación. No se elige una dosis intermedia.

## Alcance de la protección farmacológica

No se editaron los 1077 textos de pauta, 540 principios, números, citas, archivos
clínicos, flags de validación, permisos, v17 ni catálogos documentales. El asset
conserva su contador de 586 rangos numéricos: ese contador no prueba que sean
compatibles con el contrato mg/mL ni que representen todos los límites del literal.

De esos 586 rangos, 60 declaran unidades no compatibles con el contrato actual
(incluido «mg/kg producto total») y 69 cantidades/modos que una multiplicación
simple no representa. Quedan 457 para esa operación automática. Las demás
pautas siguen consultables y conservan el motivo de no cálculo. No se valida
clínicamente la bibliografía ni se habilita dato pendiente.

Se mantienen las 49 entradas legacy sin `unidad_original` bajo la semántica
canónica ya declarada por `base_calculo`. No se inventa su unidad documental ni
se certifica su procedencia; conciliar la referencia original sigue pendiente.

Una conversión g/µg/ng → mg es posible matemáticamente, pero requiere un contrato
explícito y consistente para cliente, RPC y snapshots; este parche no asume que
la cifra importada ya se convirtió. UI y mmol tampoco tienen equivalencia
universal a mg. Las herramientas de aritmética explícita por UI y unidades
siguen disponibles con parámetros revisados, separadas de esa importación.

## Historial y contrato de guardado

Los registros históricos afectados no desaparecen ni se recalculan en una unidad
incorrecta. El adaptador conserva el registro/fuente y el resumen lo marca para
revisión. Las representaciones JSON históricas se preservan; el cliente no altera
filas remotas ni reenvía registros confirmados. Registros locales sin snapshot
no se recalculan por este cambio.

`22_dose_calculations.sql` incorpora el guard para instalaciones nuevas.
`22B_dose_arithmetic_guard.sql` es una propuesta de actualización que sustituye
solo el RPC existente e introduce un helper privado, sin tocar fuentes, filas,
RLS ni permisos clínicos. Conserva los controles existentes de clínica, paciente,
especie, profesional verificado, grants vigentes, versión/fuente y recibo.

**No se aplicó a Supabase remoto.** La candidata de app incorpora el guard local,
pero el endpoint existente necesita revisión y aplicación del parche SQL en
Pruebas antes de considerar cerrado ese riesgo para clientes antiguos o llamadas
directas. Los recibos existentes se reconocen sin crear una segunda operación.

## Navegación y controles contrastados

| Flujo | Evidencia / resultado |
|---|---|
| Precarga comercial #258 → #256 | Se revisó la corrección existente de 6.2/OpenHands: unidad e identidad de la variante, selector sin valor cuando la unidad no se reconoce, canal conservado. No se reimplementó el delta visual. |
| Tabletas y bandas | No redondea a una fracción no autorizada; bandas sin coincidencia o contradictorias no generan dosis. |
| Masa, volumen, CRI, agua/alimento | Fórmulas del motor conservan unidades de entrada explícitas; porcentajes y valores no positivos se validan. UI tras reconstitución usa UI y volumen final declarados, no mg. |
| Por animal / PC | Los vectores por gato no usan peso; PC/peso corporal mantiene su denominador. |
| OCR → revisión → aritmética | Pruebas de confirmación, edición durante validación y peso revocado. No se confunde sugerencia OCR con dato confirmado. |
| Paciente/peso registrado | Pruebas de origen, vigencia, cambio de contexto y rechazo de respuesta tardía. |
| Fuentes documentales | Catálogo/SENASICA permanecen de consulta, sin promover flags de cálculo o validación. |
| Canal integración | Las pautas pendientes siguen bloqueadas en las rutas existentes; no se amplía la política beta. |

Esto es revisión de los flujos técnicos y pruebas enumeradas, no una afirmación
de haber inspeccionado todas las pantallas físicamente ni validado cada pauta.

## Verificación

- SDK Flutter 3.47.6 / Dart 3.13.5, fijado por CI.
- Antes del parche: los 9 vectores de planes dieron **5 fallos**, los 3 de conteo
  **2 fallos**, y los 11 de compatibilidad farmacológica **10 fallos** en el
  comportamiento inseguro. Datos sintéticos; se conservan logs locales.
- Tras planes/conteo: **177 pruebas aprobadas** en 22 archivos de cálculo,
  navegación, fuente, OCR, confirmación, empaque y peso.
- Tras guard farmacológico: **31 aprobadas** (dominio, catálogo, guardado compartido
  y consulta rápida); se añadió después la regresión de historial inseguro.
- SQL: `supabase/tests/run_dose_calculations.sh` **aprobado** en PostgreSQL 17
  aislado con red desactivada. Incluye instalación, actualización 22B, RPC directo
  rechazado para seis unidades y un máximo, recibos, dos cuentas, contexto y
  revocación de permisos. El helper no es ejecutable por authenticated.
- Suite completa del código funcional `66e0189fdc398acdaad0cd4cf3f363b1aca4db2f`:
  **1897 aprobadas / 1 omitida / 0 fallos**, 9 min 37 s. La omitida depende de
  TZ America/New_York. Incluye la regresión adicional de historial inseguro.
- Análisis final de nueve archivos de implementación y cinco de pruebas:
  **sin incidencias**. `git diff --check` limpio.
- En GitHub, sobre `66e0189`, ocho checks de contratos/SQL/upgrade terminaron
  success; Octopus neutral. El workflow Flutter/analyze/suite/APK debug sintética
  seguía IN_PROGRESS al cierre de este informe. No se declara CI final verde
  ni APK con backend real o distribuida. Los cambios posteriores son de informe.

Logs locales: `/workspace/work/calculos-before.log`,
`/workspace/work/calculos-widget-before.log`, `/workspace/work/pharma-before.log`,
`/workspace/work/calculos-after.log`, `/workspace/work/pharma-after.log`,
`/workspace/work/calculos-sql.log`, `/workspace/work/calculos-analyze.log`,
`/workspace/work/calculos-full.log`. Sin backend clínico ni teléfono.

Se ajustaron dos expectativas antiguas que codificaban el fallo: elegir una fila
en un límite contradictorio y tratar los 586 rangos como todos calculables. Los
nuevos tests preservan los límites inclusivos, valores no ambiguos, textos y citas.

## Entrega

Borrador para revisión de 6.2/CodeRabbit. No merge, despliegue, migración aplicada,
publicación APK, main, producción, v17 ni edición de ramas ajenas. Conciliar este
delta sobre #256; no volver a portar los archivos visuales de #258. El guard SQL
requiere su propia revisión y aplicación explícita antes del cierre de beta.
