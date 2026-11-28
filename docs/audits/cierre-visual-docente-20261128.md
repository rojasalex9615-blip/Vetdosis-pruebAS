# Cierre visual y revisión docente · 28 nov 2026

Base de app: beta/profesores-20261115, fa2e42c (PR 163). El trabajo visual de GLM se integra desde PR 164, sin cruzar la historia web. Los anuales y RPBI de web se integraron por PR 165 sobre web/public-site-initial (8c24c3e).

## Cambios de esta ronda

- Arranque Android: alternativa autorizada de logo sobre blanco uniforme. Android 12+ compone el primer plano real sobre blanco antes de la máscara; el lanzador de la app se conserva.
- Cuatro accesos de Inicio: relieve Neu, sin borde blanco ni cuadros de color alrededor de sus iconos.
- Flotante: superficie glass y escáner de precios reutilizando el lector de inventario; conserva el contexto y los controles de acceso.
- Agenda: calendario sin divisores, fecha actual, marcas glow, selección y consulta por responsable. Horario compartido de apertura/cierre del local separado del inicio/fin de servicios. Citas con fin previsto o solo inicio; en este último caso se reserva una hora sin afirmar finalización real. Los estados de atención, entrega y pago conservan sus acciones manuales.
- Disponibilidad: bloques horarios e intervalos libres según los fines previstos, incluidos intervalos de media hora. Consulta en zona de la clínica; sin configuración no se suponen espacios. Indica disponibilidad limitada cuando quedan hasta dos horas o solo intervalos menores de una hora. El mes consultado sobrevive a refrescos. La disponibilidad se refiere a citas reservadas y horario de servicios; no es una promesa de asistencia física del personal.
- Periodos Hoy/Semana/Mes/Últimos 6 meses en Agenda, gráfico de citas y tarjeta de citas de Inicio. Se amplía la proyección autorizada de citas de 90 días a seis meses conservando permisos y enmascarado. Los indicadores instantáneos de pacientes/hospital no se presentan como series históricas.
- Selectores glass en directorio y revisión; estados de revisión con etiquetas legibles y sus ámbitos originales. Campos vacíos muestran la etiqueta dentro y flotan al enfocar.
- Asistente: superficie y avatar Neu, tonos turquesa/violeta, botones y burbujas con relieve. Catálogos y calculadoras muestran siluetas de especies declaradas, sin inventar aplicabilidad ni aprobación clínica.
- Oferta comercial en Bienvenida, Producto y Planes: mensual $50/$100/$300, regular $99/$199/$499. Anual $500/$1,000/$3,000 y regular $990/$1,990/$4,990. Hospital y RPBI se identifican como próximos. No se activan cobros ni se recortan beneficios de beta.

## Base de datos y verificación

`supabase/proposed/24_appointment_booking_hours.sql` aplicado únicamente en Pruebas wtrelwtztkddfktrfdpb. No crea horarios, citas, usuarios ni concesiones de ejemplo. Tabla privada con RLS y ACL directo revocado; RPC autenticadas revalidan membresía y permisos, configuración solo administración con workspace.manage. Se conservan bloqueos, versiones, recibos, auditoría, restricciones beta y respaldo existente.

Prueba aislada `supabase/tests/run_appointment_booking_hours.sh`: apertura 09–18 y servicios 10–17; fin opcional; intervalos desde 10:30; cruces; reintento sin duplicación; reprogramación no sobrescrita por un reintento viejo; dos cuentas, clínica ajena, permisos de lectura/configuración, rechazo anónimo, ACL y helper anterior sellado. Aprobada. Inspección remota: tabla nueva con cero filas; RLS activa; sin lectura/escritura directa ni ejecución anónima; guard beta activo y proyecciones antiguas de 90 días sustituidas.

Advisors conserva seis grupos previos: dos vistas security-definer, cinco search_path mutables, dieciséis funciones ejecutables por anon y otros hallazgos anteriores. Esta ronda añade únicamente la tabla privada sin políticas (sin ACL de cliente) y dos RPC definer autenticadas con controles explícitos. No se declara que el proyecto entero esté libre de avisos.

Capturas de widgets con fuentes e iconos reales: 360 px claros y 320 px oscuros con texto 1.6; no son capturas del APK instalado. Las pruebas manuales continúan pendientes por indicación de Ale: matriz 50 casos, 25 antes del grupo. El APK final debe cotejarse por BUILD-INFO, no por la etiqueta móvil del release.

## Respuestas a Claude con evidencia

1. **c3d6f413** terminó en verde. Corrida [46126044826](https://github.com/rojasalex9615-blip/Vetdosis-pruebAS/actions/runs/46126044826), job 140920764440: `1456 tests passed, 1 skipped`, cero fallos. La omitida es el caso DST de hospital. Su compilación firmada [46126044318](https://github.com/rojasalex9615-blip/Vetdosis-pruebAS/actions/runs/46126044318) también terminó correctamente. La entrega posterior 67ccdb3 tiene su propia corrida [46174464092](https://github.com/rojasalex9615-blip/Vetdosis-pruebAS/actions/runs/46174464092), 1,519 aprobadas y una omitida en local, y APK firmado 218052680. La verificación técnica incluye análisis, pruebas, compilación, configuración Pruebas, manifiesto, versión, firma y digest; no significa validación clínica ni aceptación en teléfonos.

2. **El canal beta permite referencias sin aprobar intencionalmente para revisión.** `lib/modules/doses/domain/pauta_review_gate.dart` permite beta/desarrollo y excluye canales que empiezan por integr. `APP_CHANNEL` no es un filtro de profesores. El workflow build-test-apk.yml usa beta y `build_channel.dart` restringe ese canal al proyecto Pruebas. En la inspección del 28 nov, beta_policy tiene admissions_enabled=false y enforcement_enabled=false: modo interno, no una barrera exclusiva de docentes. Autenticación, membresía y permisos siguen siendo controles separados. La visibilidad de un catálogo no demuestra aprobación clínica de sus pautas. Ale confirma el uso docente con cálculos y datos visibles.

3. **7599d36a no es ancestro de la beta.** Se portó una variante más restrictiva por c5085d8/PR 160. AGROVET-SULTRIVET-AVES sí calcula con la referencia exacta `por kg de peso` → 1 kg; lo prueba `test/manufacturer_pauta_test.dart`. Antes de esta ronda: 342 calculables entre 1,197 filas. Se corrigió además PC/P.C. cuando la referencia es inequívoca: ahora 346: se añaden cinco referencias inequívocas PC y se excluye una ficha Sural con alternativas por peso/individuo. La abreviatura exacta x kg se reconoce como peso corporal. No se fuerza el supuesto de 378 ni se habilitan kg genéricos, alimento, peso seco, rangos o alternativas como `por kg de PC o por gato`. Son filas con precarga proporcional interpretable, no pautas aprobadas. Ale aclara PC = peso corporal y por gato = por individuo. Se añade Dosis fija por individuo a las operaciones manuales: cantidad por individuo × número entero de individuos, sin usar peso. La ficha mixta conserva ambas modalidades y cantidades literales, sin precargarlas juntas.

4. **8bc7bd17 sí está integrado.** `review/dashboard-integrity-20261127/README.md` y `test/dashboard_data_integrity_test.dart` documentan y prueban el cambio. La base anterior mostraba una granja de 480 vacas; la sustitución por repositorios y vacíos entró en la integración de #145 y fue completada por 8bc7bd17. Se quitaron lista fija de medicamentos con dosis/retiros llamados oficiales, receta prellenada con éxito de emisión inexistente, rangos fisiológicos sin fuente y valores de calculadoras sustituidos por 1. También se eliminó la mezcla de clínica/especie por respuestas tardías y fechas inventadas como actuales. Sin datos se muestran estados vacíos; ante fallo se muestra error, no cero. No se colocan animales ni eventos de demostración en datos de la clínica.

5. **62a627f5 y la app actual contienen los mismos siete perfiles**, en `assets/clinical/aviculture/guia_linea.v1.json`:

| Perfil | Sistema / edición | Tablas |
|---|---|---|
| Bovans Brown | Jaula, L6230-1 sin año impreso | Semanas 1–18 |
| Bovans Brown | Piso/alternativo, L6230-1 sin año impreso | Semanas 1–18 |
| Hy-Line Brown | Jaula, diciembre 2025 | Semanas 1–18 |
| Hy-Line Brown | Piso/alternativo, mayo 2026 | Semanas 1–18 y densidades |
| Lohmann Brown-Classic | Jaula, diciembre 2019 histórico | Semanas 0–18 |
| Lohmann Brown-Classic | Jaula, 08/21_V01-24 | Semanas 0–18; esta edición no aporta consumo semanal, se captura |
| Lohmann Brown-Classic | Piso, abril 2018 histórico | Semanas 0–18 |

Son perfiles/tablas extraídos, con URL, página, fecha de consulta y SHA-256; no se empaquetan los manuales PDF completos. Hy-Line semana 18 no reutiliza mortalidad reiniciada de postura para crianza. Lohmann distingue cifras orientativas de presupuesto de límites de ración. No están cargadas todas las líneas de cada marca: no se incluyen, por ejemplo, Hy-Line W-80/Silver Brown o Bovans White como perfiles de crianza. La referencia W-36 Parent Stock de incubación es un módulo separado, no un perfil de crianza de postura. Permanecen identificadas las ediciones históricas; no se presentan como guías actuales ni se mezclan sus cifras.

## Integración de GLM

Se incorporan por merge los tres commits de PR 164 (hasta b4ebb2c): centrado de iconos, estadísticas compactas de caja, ayuda de inicio de sesión y pulido del menú. La eliminación de grupos duplicados se limita al cajón; Más conserva Producción y Exóticos. También se completa el icono gris de la búsqueda principal. `test/work_area_navigation_test.dart` comprueba ambos usos.

Selectores de periodo compactos, alineados a la derecha y con glow morado. Chat claro: degradado verde, turquesa, azul y violeta con contraste comprobado. Las capturas de widgets y sus limitaciones están en `review/cierre-visual-20261128/README.md`.
