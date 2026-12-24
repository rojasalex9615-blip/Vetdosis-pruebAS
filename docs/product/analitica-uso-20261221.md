# Analítica de producto · VetDosis Pro

## Fase 1 (#287)
Panel de administración global tras 2FA. Conteos de Auth y vínculos a sesiones beta, con registros por día UTC. No son aperturas, instalaciones ni retención. La pantalla informa cuándo un indicador está sin medir.

### Revisión del cierre
La consulta de crecimiento es opcional e independiente de la lista de administración; un fallo o demora deja los indicadores sin datos sin bloquear controles. Las respuestas obsoletas se descartan al perder MFA, cambiar repositorio o refrescar. La función exige `private.require_platform_admin()` existente (09A revisada/instalada explícitamente). Si la tabla de vínculos (09B) o columnas necesarias no están instaladas, devuelve nulo solo para ese indicador, mantiene conteos de Auth. No ejecutar la migración de crecimiento como sustituto del aprovisionamiento y verificación de MFA.

## Fase 2 (propuesta SQL, NO aplicada)
`supabase/proposed/product_usage_analytics_20261221.sql` propone presencia diaria por cuenta y módulo. No se deben guardar datos clínicos ni texto libre.
- Configuración apagada por defecto, requiere aviso publicado con versión y hash revisados. Consentimiento separado, voluntario, explícito y revocable; negarse no bloquea el uso de la app.
- El cliente obtiene estado y registra la elección de la cuenta autenticada. Enviar eventos solo tras aceptación explícita; al retirar permiso dejar de enviar inmediatamente y pedir borrado de las contribuciones previas.
- Se envía únicamente un módulo enumerado y plataforma (Flutter Android, iOS, web u otra). El día lo fija el servidor. No enviar nombres de usuario, identificadores de pacientes/clínicas, dosis, recetas, búsquedas, prompts, documentos, ubicación, URLs ni mensajes.
- Un registro por cuenta/día/módulo/plataforma. La administración recibe solo cuentas distintas agregadas. No llamar a esta información anónima: los UUID de Auth son seudónimos y se mantienen privados.
- Ventanas 1, 7 y 30 días de calendario UTC con día actual parcial. DAU/WAU/MAU: cuentas que optaron por medición y enviaron app_open durante la ventana. Uso de módulo: cuentas distintas que abrieron ese módulo; no número de acciones ni resultado clínico. No extrapolar a quienes no optaron.
- Conservar un máximo propuesto de 90 días: programar, probar y monitorizar purga diaria antes de activar. Borrar las filas al retirar consentimiento. No exponer conteos desglosados por cuenta o clínica.
- No instrumentar la pantalla de administración de plataforma. No enviar en segundo plano; registrar app_open una vez por día de uso en primer plano y entrada explícita a cada módulo. Evitar reintentos ruidosos en offline, no bloquear funciones clínicas por fallo de analítica.
- Integración Flutter pendiente: consentimiento y estado en configuración; puntos de captura en navegación de módulos y apertura autenticada. Compilar y probar antes de activar. Integración con aviso de privacidad pendiente.

## Fase 3 (eventos y fuentes adicionales por revisar)
| Indicador | Fuente / definición |
|---|---|
| Finalización y bloqueo de calculadoras | Evento enumerado de resultado sin valores de dosis o fármaco. Requiere contrato nuevo e idempotencia. |
| Escáner exitoso/fallido | Resultado enumerado, nunca imagen ni código. |
| Retención D1/D7/D30 | Cohortes de apertura autenticada con consentimiento y retorno en días definidos. No confundir último login con retención. |
| Duración y sesiones | Medición específica de primer plano con cierre por inactividad; no inferir duración a partir de tokens. |
| Visitas web | RUM Cloudflare una vez verificado beacon del bundle integral; no exponer token administrativo en Flutter. |
| Descargas | Evento de reconstrucción y checksum de APK completados (no instalación); deduplicar reintentos. |
| Venta/suscripción | Fuente de facturación verificada; evitar prometer conversión con datos incompletos. |
| Calidad técnica | Errores y latencias agregados, sin cuerpos de solicitudes ni información clínica. |

## Puertas antes de activar fase 2
1. Revisar aviso y texto de consentimiento, control de retirada y política de conservación.
2. Ejecutar SQL en una BD aislada con datos sintéticos: apagado por defecto, sesión no autenticada, rechazo de módulos/plataformas ajenos, opt-in y retirada, deduplicación, rechazo de autoridad de plataforma para telemetría, MFA de estadísticas, concurrencia retirada/evento, purga y cambio de aviso.
3. Revisar seguridad/ACL con CodeRabbit y responsables de privacidad.
4. Integrar Flutter, verificar flujos Android/web, ausencia de tráfico antes del opt-in y continuidad clínica sin red.
5. Migración autorizada, programar purga y publicar aviso; habilitar mediante change control. Verificar métricas con cuentas de prueba y marcar denominador opt-in.

Esta propuesta no activa seguimiento ni modifica los permisos profesionales, los datos de pacientes, el portal desplegado o la APK pública.

### Relevo de privacidad (#289 a candidata integral)
- Recuperación del cliente sobre #292; `usageFactory` es inyectable, pero **main.dart no la configura**, de modo que ninguna versión real recoge eventos. Ajustes muestra consentimiento solo si se inyecta el servicio de una cuenta autenticada. No hay aceptación implícita.
- Texto exacto del aviso publicado por RPC, comprobación SHA-256, consentimiento ligado a versión/hash. Revocación local inmediata, marca durable por cuenta y retiro remoto antes de permitir nuevo consentimiento. Cola de presencia diaria sólo en memoria y limitada al catálogo enumerado, purgada al revocar/cambiar cuenta/fecha; no conserva horarios ni datos clínicos.
- La propuesta SQL sigue desactivada. Excluye administradores, registros de avisos antiguos y cuenta sin consentimiento; prueba desechable separada.
- La apertura se prueba vía SessionRouteGuard con servicio inyectado. Los hooks de módulos autorizados al montar la vista envían sólo el enum y nunca un resultado clínico; no hay hooks de subfunciones anidadas. La factory real sigue sin activarse. Propuesta separada `product_usage_lifecycle_20261223.sql` con IDs aleatorios por cuenta-instancia únicamente después del opt-in, sesiones al inicio frío y tras ≥30 minutos en segundo plano y recibos deduplicados. Primer arranque observado de instancia nativa ≠ instalación física/tienda; web es otra categoría. Cohortes D1/D7/D30 por primera sesión observada en ciclo de consentimiento, días exactos UTC completos, numerador y denominador separado. Clasificación external/test/internal sólo explícita por titular de datos; sin clasificación queda unknown y no se cuenta como externo. No clasificar por email ni inventar. Duración, conversión enlazada y eventos de resultados clínicos permanecen sin medir. No inferirlos de la presencia diaria ni del login. Antes de activar: aviso analítico explícito revisado, RLS y concurrencia en entorno desechable, purga programada, revisión independiente, QA Android/web y autorización de migración.

El panel global sólo consulta agregados opcionales tras MFA y tras cargar administración; una RPC inexistente, denegada o tardía no bloquea controles. Separa clases de cuenta elegidas, aperturas diarias/semanales/mensuales, sesiones e instancias observadas, cohortes maduras y módulos. No usa correos ni datos clínicos. Las cuentas sin clasificación no aparecen en externas.

## QA local en una compilación de pruebas
`VETDOSIS_USAGE_QA_MOCK=true` sólo construye la fábrica sintética si
`APP_CHANNEL=beta` y `SUPABASE_URL` coincide exactamente con la URL aprobada
de Pruebas definida en build_channel.dart. El valor por omisión es false.
La fábrica no recibe el cliente Supabase, ni ID de cuenta real, ni almacén de
preferencias; descarta los recibos simulados y conserva únicamente estado
efímero en RAM. El aviso mostrado dice PRUEBA LOCAL SINTÉTICA, no es un
aviso publicado. La cuenta y navegación existentes conservan sus guardias.
No usar este flag para distribuciones; no se cambia ningún secreto, flujo de
publicación o APK candidata. El servicio Supabase continúa sin cablear a main.
La revocación offline durable se prueba por separado con el contrato sintético.
No habilitar captura real hasta aprobación del aviso, política apagada por
omisión, ACL/grants/RLS verificados, QA específico con cuentas sintéticas,
purga autorizada y validación de concurrencia/revocación.

### Métricas adicionales antes de habilitación
- Duración: requeriría medir intervalos de primer plano con reloj monotónico,
  finalizar o acotar al ir al fondo y no extrapolar si el proceso muere.
  Sólo buckets agregados, sin cronología individual ni tiempo exacto de acción.
- Función completada: instrumentar únicamente éxito del flujo confirmado, enum
  versionado y deduplicación; jamás dosis, fármacos, paciente, texto OCR/IA o IDs
  clínicos. Una apertura no confirma una finalización.
- Descargas: HTTP/entrega de bytes o enlace no prueban instalación; instalaciones
  certificadas requerirían fuente de tienda/atestación compatible y no recopilar
  huellas del dispositivo. Conversión web-app no se enlaza sin consentimiento y
  diseño explícito, y no se deduce de totales independientes.
No se amplía el contrato ni se crea métrica alguna para estos tres puntos.
