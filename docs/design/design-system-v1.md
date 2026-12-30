# VetDosis Pro · Sistema de diseño 1.0

## Criterios de la beta

La ficha de hospitalización guía la lectura de datos clínicos. Ajustes sirve de referencia para listas largas y Producción para elegir categorías. Las propuestas experimentales se evalúan por separado. Conserva el componente actual cuando ya cumpla el objetivo.

| Función | Acabado y comportamiento |
|---|---|
| Lectura y módulos | Perla en claro, grafito en oscuro, relieve Neu suave y texto Plus Jakarta Sans. Una sola sombra por nivel de agrupación. |
| Categorías | Combina azul cielo, menta, violeta, lila y rosa. Asocia cada tono a un significado estable. Acompaña el color de icono y etiqueta. |
| Acciones | Degradado de marca y halo corto en la acción principal. Para las secundarias, perla, borde fino o pastel. Al pulsar, reduce la luz exterior. |
| Datos clínicos | Círculo de cristal con color difuminado y borde luminoso en constantes. Iconos pequeños y neutros para especie y fecha. Valores y unidades quedan fuera del brillo. |
| Alertas | Coral translúcido y halo exterior para avisos activos. Ámbar para precauciones. Expresa la urgencia con texto e icono. Los pendientes ordinarios toman el acento del tema. |
| Movimiento | Las huellas reflejan avance real, con conteo legible. Respeta la reducción de movimiento. En alto contraste prioriza contornos y lectura. |
| Navegación | Rayo central elevado y selecciones laterales dentro de la barra. Deja espacio para el último elemento y la zona segura del dispositivo. |

## Etiquetas y ejemplos de entrada

- Un solo título por pantalla. Si el encabezado ya identifica el campo, conserva una pista de formato o ejemplo y evita repetir el título en la etiqueta flotante. Si la etiqueta es suficiente, elimina el encabezado redundante.
- Usa el contador nativo a 11 puntos con escalado del sistema. Deja 12 dp entre el contador y la entrada siguiente cuando no haya separación en el contenedor.

- En acceso y campos donde importa la unidad o el formato, deja la etiqueta flotante visible. Conserva el tamaño del dato que escribe la persona.
- En búsquedas, perfil y formularios largos, usa una etiqueta interior que suba al enfocar. Muestra un ejemplo breve en letra pequeña solo si el campo está vacío y tiene el foco. Al escribir, conserva la etiqueta y retira el ejemplo.
- Los ejemplos son pistas visuales. Mantén fuera de esas pistas los avisos de seguridad, los errores y cualquier instrucción que deba seguir visible al escribir.

## Aplicación en Flutter

- Reutiliza la paleta de `lib/vet_ui/vet_theme.dart` y los símbolos de `VetIcons`. Usa iconos sueltos para datos auxiliares y cuadros pastel para accesos. Evita que una sola tonalidad domine toda la pantalla.
- Consulta `AppHeadingScope` antes de duplicar el título de la barra. Conserva el encabezado cuando la pantalla se abre por separado.
- Utiliza `VetNeuChoiceStrip` en filtros horizontales. Reserva una zona para el indicio de desplazamiento y comprueba el último filtro.
- Reutiliza `neuButtonStyle`, `AccentGlow` y `BrandProgressBar`. En listas densas limita la iluminación a los estados relevantes.
- En cada revisión comprueba temas claro y oscuro, texto ampliado, ancho de 320 y 360 dp, selección, estados vacíos y contenido largo. Registra por separado las pruebas en Flutter y en teléfono.

## Antecedentes de la propuesta inicial

Las siguientes referencias, nombres tentativos y tareas históricas documentan el punto de partida. Para la beta prevalecen los criterios anteriores y los componentes actuales del repositorio.

## Jerarquía de fuentes
1. `ui_kit_neum_rfico_flat_botones_round_full.html`: componente base para tarjetas, controles, chips, botones y navegación.
2. `ui_kit_tokens_neum_rficos_oficiales (1).html`: paleta alternativa y reglas de neumorfismo; solo se incorporan los elementos no contradictorios con la base.
3. `dashboard_resumen_cl_nico_soft_neumorphism (1).html`: referencia de distribución del inicio, selector de práctica y tarjetas resumen.
4. `02._agenda_y_citas_cl_nicas_luminous_neumorphic.html`: distribución de agenda, filtros y tarjetas de citas.
5. `vetdosis_pro_logo.html`: contiene una cadena SVG codificada en Base64; tratarla como fuente vectorial, revisar antes de empaquetar.

## Tokens visuales
| Token | Valor | Uso |
|---|---|---|
| background | `#F1F4F8` | lienzo principal |
| surface | `#F7F9FC` | tarjetas |
| raised | `#FFFFFF` | controles elevados |
| shadowLight | `#DDE4EE` | relieve neumórfico |
| textPrimary | `#0B1C30` | títulos y texto sobre claros |
| textSecondary | `#64748B` | texto secundario, revisar contraste en tamaño pequeño |
| turquoise | `#28D7D1` | acción/selección, con texto oscuro cuando lo exija contraste |
| cyan | `#49DFF0` | acento |
| mint | `#61E2D0` | acento |
| lavender | `#C8B5F6` | acento suave |
| lilac | `#AE92F3` | acento |
| violet | `#7D7AF2` | acento |
| purple | `#7C4DFF` | selección y acciones secundarias |
| purpleDeep | `#632CE5` | gradientes puntuales |
| pink | `#FF4FB3` | acento de marca, **no** codificar peligros clínicos solo por estética |

**Restricciones:** nada de verde esmeralda oscuro como color global; no introducir paletas nuevas por pantalla. Tipografía de referencia: Plus Jakarta Sans con alternativas del sistema. Contraste WCAG AA y dianas táctiles >=48 dp deben verificarse por componente: los colores decorativos no necesariamente sirven como color de texto.

## Componentes base Flutter (crear con nombres consistentes)
- `VetSurfaceCard`: tarjeta clara de relieve suave con alternativa compacta.
- `VetActionButton`: primary gradient, secondary solid, neutral outline, destructive con color semántico.
- `VetIconTile`: acceso a módulo (icono + título + subtítulo opcional).
- `VetFilterChip` y `VetSegmentedControl`.
- `VetInput`: campo en relieve interno, con validación y teclado contextual.
- `VetBadge`: estado semántico con texto además del color.
- `VetPracticeSelector`: Pequeñas especies / Exóticos / Grandes especies–Producción.
- `VetWorkspaceHeader`: espacio activo, usuario y notificaciones; título profesional solo si habilitación verificada.
- `VetBottomNavigation`: definir destinos en función de jerarquía y pruebas de usabilidad; no fijar seis pestañas sin revisión.
- `VetEmptyState`, `VetLoadingState`, `VetErrorState`, `VetPermissionDenied`.

## Selección y lectura clínica en la beta

- Usa tarjetas perla con relieve suave para accesos. En listas de calculadoras, toma el tono del icono como acento de la tarjeta.
- Reserva `NeuStatTile.selectionGradient` para modos excluyentes con fondo luminoso y texto oscuro. Solo la opción elegida lleva el degradado y la marca de selección. En alto contraste se conserva la marca sin el degradado.
- Agrupa cantidades y unidades en el resultado. Deja espacio antes de las advertencias y conserva su icono y su texto.
- En Recetas, usa ámbar para autorización pendiente, lila para borrador y menta para emitida. Mantén el nombre del estado visible.

## Producción, inventario y venta

- En Producción, usa una tarjeta por acción con el icono sobre una placa de color. Con texto grande, coloca el icono arriba si falta espacio para el título.
- Agrupa los lotes en una tarjeta y las alertas en otra. Cada fila pertenece a la superficie de su sección. Reserva el halo de las cifras para los indicadores de resumen.
- En Inventario, distingue las acciones por relieve, fondo o contorno. Mantén el aviso de caducidad por escrito sobre el fondo translúcido del lote.
- En el punto de venta, usa `NeuStatTile.tintedSelection` para el método elegido. Conserva el contorno y la marca de selección al desactivar el degradado en alto contraste.

## Reglas de funcionamiento
- **Ámbito:** el selector de práctica cambia opciones especializadas; el espacio de trabajo determina de quién son los datos; los permisos autorizan acciones. No son el mismo filtro.
- **RLS y servidor:** ocultar botones no sustituye autorización en Supabase.
- **No inventar datos clínicos:** dosis, pautas, contraindicaciones, normas y estados de paciente deben provenir de datos verificados o ser DEMOSTRACIÓN claramente identificada.
- **Accesibilidad:** no usar color como única señal; valores y textos deben ser legibles, en especial en mini-tarjetas y gráficos.
- **Estados:** diseño para vacío, sin conexión, cargando, permiso denegado, error, acceso beta caducado.
- **Android:** eliminar barras de estado iOS simuladas; utilizar el sistema operativo real. Fuentes y SVG deben incorporarse como recursos locales/licenciados, sin CDN para tiempo de ejecución.

## Orden de integración seguro
1. Tomar captura/código del tema Flutter actual y comparar tokens; no sobrescribir `lib/core/app.dart` sin coordinación con 6.1.
2. Implementar tokens y componentes en una rama de diseño separada sin cambiar RPC, permisos o backend.
3. Crear una pantalla de catálogo de componentes (debug-only) con estados interactivos y prueba de tamaños distintos.
4. Migrar **Inicio** como piloto; comparar contra HTML de Dashboard y APK actual. Reusar el selector de práctica.
5. Migrar **Agenda** con pruebas de navegación, carga y estados; no sustituir la lógica existente de citas.
6. Después: pacientes, cálculos, hospitalización, vademécum y los módulos de administración.
7. Revisar Flutter analyze/tests, capturas en Android real y accesibilidad antes de integrar con main.

## Inventario de decisiones pendientes
- Confirmar la jerarquía exacta de la barra inferior y el menú contextual.
- Definir estados semánticos (éxito, advertencia y peligro) separados de la paleta de marca.
- Elegir cuáles gradientes y sombras se permiten en pantallas densas.
- Resolver variantes de pantalla oscura por separado; el conmutador visual del HTML no implica soporte real.
- Auditar módulos prometidos frente a funcionalidades Flutter y Supabase antes de rotularlos como activos.

## Nota de traspaso a 6.1 / Codex
> Usar estos HTML como referencias, NO pegar HTML ni Tailwind dentro de Flutter. Primero presentar inventario del tema actual y plan de cambios por archivos, y esperar aprobación antes de editar pantallas integradas. El trabajo de Storage/IA y controles beta queda fuera de este alcance visual.
