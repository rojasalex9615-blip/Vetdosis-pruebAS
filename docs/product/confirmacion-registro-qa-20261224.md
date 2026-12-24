# Confirmación de registro: propuesta QA para VetDosis Pro

**No desplegada.** Esta parte se apila sobre #301: una cosa es la solicitud de registro y otra la verificación de correo.

- Crear cuenta: conservar aviso «Revisa tu correo» y el flujo anterior.
- Tras el enlace, la misma ruta HTTPS de QA abre Android si la asociación del dominio con la APK firmada está verificada, o Flutter web si no hay app. En Android procesa al abrir; en web requiere Confirmar correo para evitar que los previsualizadores de email consuman el enlace.
- Mostrar «¡Registro exitoso!» solo con una respuesta de verificación real que incluya confirmación de email y sesión nueva. Revocar exclusivamente esa sesión aislada, no persistir credenciales, conservar una sesión previa si existe; botón Iniciar sesión en ausencia de ella.
- Expirado/reutilizado/incorrecto, 429 o red: jamás mostrar éxito ficticio. La recuperación de contraseña, MFA, OAuth y sesión habitual no cambian.
- La ruta acepta solo HTTPS y host QA exacto: `https://vetdosis-registro-qa.pages.dev/app/confirmar-registro/`. No reutilizar la ruta informativa /bienvenida/registro/ ni modificar Site URL general.

## Integración de QA (pendiente de CI y publicación de host de pruebas)

1. Compilar Flutter desde el SHA exacto de la rama con APP_CHANNEL=beta y la URL/llave publicable de Pruebas usando secretos ya administrados, no incluir claves privadas. Ejecutar pruebas de registro/confirmación, CI de portal y Android.
2. Montar carpeta /app/confirmar-registro/ (assemble_portal.py) con base /app/. Servir exclusivamente en host QA acordado. Sin analítica automática ni terceros: noindex, referrer no-referrer, no-store para la ruta. Verificar que no hay redirecciones abiertas ni envío del token a otros dominios.
3. Crear assetlinks.json solo usando apksigner verify --print-certs de la APK de QA firmada real. Usar scripts/web/registration_assetlinks.py --cert-sha256 <huella> --output <raíz de QA>. Verificar ruta /.well-known/assetlinks.json, HTTPS directo 200 y Content-Type application/json. No publicar un certificado ficticio ni modificar firma de distribución. Comprobar enlace Android en teléfono; si no se abre en app, web confirma.
4. No modificar plantilla de Supabase hasta que el host y APK estén verificados y Ale autorice probar el flujo de correo en el entorno de Pruebas. Guardar plantilla original. La plantilla por el momento puede personalizarse en español con `{{ .ConfirmationURL }}` sin cambiar la ruta ni añadir un hook.
5. Luego, solo como plantilla Confirm sign up de QA, el botón usaría:

```html
<a href="https://vetdosis-registro-qa.pages.dev/app/confirmar-registro/#token_hash={{ .TokenHash }}">Confirmar mi correo</a>
```

No guardar ni reenviar el hash del token; se transmite al servidor de Pruebas en POST de verificación y se elimina de la barra de dirección. Desactivar seguimiento de clics del SMTP. No usar el enlace en Recovery/Magic link/Invite ni habilitar Send Email hook. No inventar confirmaciones.

## QA de extremo a extremo
Cuenta ficticia con buzón autorizado: éxito en Android instalado, Android sin APK y escritorio; repetición/expiración, enlace sin hash, mala conexión y reintento; existente inicio de sesión permanece; comprobar inicio manual tras confirmar. Verificar los flujos de recuperación y OAuth sin modificaciones. Habilitar luego por autorización independiente en la web oficial solo tras decidir un dominio de enlaces estable y la asociación de firma; el QA no cambia producción.
