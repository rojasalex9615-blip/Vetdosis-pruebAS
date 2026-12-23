# Portal de continuación — registro y suscripción
Base del portal: #286. El cambio no ejecuta pagos, altas de usuarios, migraciones ni escrituras remotas.

| Flujo | ES | EN | Qué significa |
| --- | --- | --- | --- |
| Formulario de alta aceptado, sin sesión | /bienvenida/registro/ | /en/welcome/registration/ | Revisar correo; no prueba identidad ni confirmación. |
| Interés de plan, cobro explícitamente desactivado | /bienvenida/solicitud/ | /en/welcome/interest/ | Consultar la solicitud; no es un pago. |
| Regreso de checkout | /bienvenida/suscripcion/ | /en/welcome/review/ | Consultar estado e historial, nunca activar beneficios. |
| Regreso de cancelación | /bienvenida/cancelada/ | /en/welcome/cancelled/ | Verificar estado antes de reintentar; no afirma que no haya cargo. |

Las páginas son estáticas, no leen sesión, no comparten correo/IDs/tokens con la URL, no indexan y no cargan telemetría dedicada. Usan la marca del portal y enlaces a la aplicación, Android y soporte. El callback actual de Supabase, OAuth y recuperación siguen en Flutter; no cambiar Site URL ni allowlist para apuntar a estas páginas. El registro con sesión inmediata continúa el onboarding interno. En Android y en un cliente Flutter fuera de /app/ se conservan los mensajes internos.

**Interés con cobros desactivados:** la UI usa solamente códigos de categoría disponibles y válidos para el espacio autorizado (individual/clínica), nunca transforma Individual Completo en otro plan. El catálogo comercial y los montos/códigos borrador del backend todavía deben conciliarse antes de habilitar pagos; la solicitud no reserva precio ni garantiza la oferta. Las solicitudes devueltas por el RPC se muestran sin acción de pago mientras el flag es falso. No se modifica la autorización del servidor.

**Stripe:** no se modifican los parámetros de checkout ni su idempotencia y no se llama a la pasarela. El portal convierte los retornos existentes `/?subscription=review` y `/?subscription=cancelled` en páginas de continuación. Rechaza parámetros desconocidos, duplicados y fragmentos. El webhook firmado sigue siendo la autoridad sobre el pago. No habilitar cobros por este cambio.

## Puertas de entrega
1. Integrar y revisar el portal Astro de #283/#286 y este cambio con la candidata Flutter autorizada; no mezclar ramas históricas ni main. Verificar el diff de los archivos Dart contra #284/#287/#289 y siguientes HEAD.
2. `(cd site && npm ci && npm run check:portal)`. Ejecutar `node --test supabase/tests/ai_billing.test.mjs`, `flutter test test/auth_test.dart test/portal_continuation_test.dart test/ai_plans_test.dart`, análisis y suite de la candidata.
3. Compilar Flutter web con base /app/, ensamblar el portal completo con los APK verificados (no sustituirlos) y validar todas las rutas. Hacer prueba de móvil en un deployment de prueba, con cuenta sintética autorizada, sin cobro real: alta, error de alta, confirmación email, OAuth y recuperación intactos; interés, ambos retornos sintéticos, inicio, estado de plan, APK y enlaces.
4. Publicar solo tras la aprobación de integración y pruebas. Mantener rollback del artefacto completo anterior. No desplegar Astro separado sobre el portal /app/ existente.

Los eventos de una página de continuación no equivalen a una conversión verificable; contar la cuenta confirmada desde Auth y un pago desde el sistema verificado, no desde la ruta.

## Web Analytics
La configuración leída de Cloudflare para vetdosis-pro.pages.dev tiene instalación automática desactivada. Se incorpora el token público de su snippet (no es una credencial API) y el beacon manual documentado por Cloudflare. Solo se carga en las cuatro rutas informativas del origen HTTPS exacto, sin query ni fragmento, respetando DNT/GPC y evitando duplicados. No se genera tráfico RUM desde localhost, previews, Flutter /app/, retorno de checkout o continuación. No se ha generado un evento real de prueba. Después del despliegue integral inspeccionar HTML/DOM y observar recepción de eventos reales; si no aparecen, comprobar CSP y estado del sitio. No confundir faltantes de medición con cero visitas.

Referencia técnica: https://developers.cloudflare.com/web-analytics/get-started/ y https://developers.cloudflare.com/web-analytics/faq/.

## Evidencia local (22 dic, MX)
- Se reconstruyeron fuentes/assets del HEAD base y se cotejaron los blobs de identidad y contenidos de la web (incluido comercial); `npm ci` y `npm run check:portal` correctos: 12 rutas.
- Chromium aislado: 8 rutas × 4 anchos (320/360/414/1366) sin overflow horizontal, marca cargada, CTA visible; inspección visual de registro a 360 y 1366; tres retornos antiguos y dos URLs de prueba con parámetros/fragmentos sensibles no desviadas.
- Diez condiciones de beacon en navegador con todas las solicitudes externas interceptadas; **ningún evento real**.
- 14 pruebas Node del contrato IA/pagos aprobadas. Ensamblado de enlaces aprobado con árbol público real y sustitutos sintéticos de Flutter, sin empaquetar APK.
- Flutter SDK no disponible localmente: análisis, pruebas Dart, build Android/web y prueba real autenticada quedan a cargo de CI y QA antes de publicar. No se ha cambiado el estado activo de pagos ni la configuración de RUM.
