# Sentry opcional para beta Flutter

Sentry no se inicializa salvo que el build sea beta y configure explícitamente
`SENTRY_ENABLED=true` junto con un DSN HTTPS válido en `SENTRY_DSN`. Sin esos
valores, la aplicación arranca normalmente sin iniciar el SDK. El error reporter
es opcional y un fallo de inicialización no bloquea la apertura de la app.
La dependencia Sentry 10 requiere Dart 3.12 y Flutter 3.44 o posterior.

Para una compilación beta de prueba, añadir estos argumentos de compilación a
los `--dart-define` existentes:

```text
--dart-define=SENTRY_ENABLED=true
--dart-define=SENTRY_DSN=<DSN-del-proyecto-de-pruebas>
```

En CI, mantener el DSN del proyecto de pruebas en una configuración de
repositorio protegida y proporcionar ambos defines solo al job beta autorizado.
El DSN identifica el endpoint de ingestión y no es una credencial de
autenticación; nunca incluir una clave administrativa ni un token de cuenta.
No se requiere ningún secreto de Sentry adicional ni se incluye un valor secreto
en el repositorio. No configurar DSN de producción ni habilitar el servicio de
pago para probar esta integración.

La integración aplica una lista permitida al evento enviado: conserva solo el
identificador de evento, fecha, plataforma, nivel, entorno beta, huella fija y
texto genérico de error.
Descarta excepciones/mensajes originales, stack traces, usuario, contextos,
solicitudes y cuerpos HTTP, breadcrumbs, adjuntos, capturas, jerarquía, etiquetas,
datos adicionales, transacciones, módulos, hilos y campos desconocidos. También
desactiva PII predeterminada, capturas, jerarquía de vistas, replay, breadcrumbs,
sesiones, trazas, perfiles, fallos HTTP y captura nativa de crashes. No adjuntar
archivos ni registrar datos clínicos o de propietarios en Sentry. En Android se
desactiva también el auto-init y el handler NDK nativo en el manifest; el SDK
solo puede iniciarse por la puerta opt-in beta.

La prueba `test/sentry_privacy_test.dart` usa únicamente identificadores y
contenidos sintéticos; no inicia un cliente de red ni transmite eventos.
