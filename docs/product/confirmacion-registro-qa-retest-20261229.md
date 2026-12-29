# Confirmación QA: hallazgo del 29 de diciembre

La app web de QA creó la cuenta ficticia, mostró el aviso modal y Supabase envió el correo con la marca VetDosis. El correo fue confirmado desde otro dispositivo y la base registró email_confirmed_at, con cero sesiones. Sin embargo el enlace abrió la página de bienvenida informativa, no el comprobante de éxito.

Se distingue el aviso después de solicitar registro de la confirmación real. El cliente beta web en el host QA exacto ahora usa un redirect específico de confirmación exclusivamente al registrar. Recuperación y OAuth no se alteran; el sitio oficial tampoco cambia.

**Para completar el nuevo ensayo (no ejecutado):** añadir al listado Redirect URLs de Pruebas únicamente `https://vetdosis-registro-qa.pages.dev/app/confirmar-registro/`. No cambiar Site URL ni eliminar entradas. Mantener una copia exacta de la plantilla Confirm signup vigente; condicionar únicamente la URL del botón a `.RedirectTo` igual a ese destino, preservando `{{ .ConfirmationURL }}` en cualquier otro caso. Ejemplo (adaptar solamente el href del botón):
```html
<a href="{{ if eq .RedirectTo "https://vetdosis-registro-qa.pages.dev/app/confirmar-registro/" }}https://vetdosis-registro-qa.pages.dev/app/confirmar-registro/#token_hash={{ .TokenHash }}{{ else }}{{ .ConfirmationURL }}{{ end }}">Confirmar mi correo</a>
```
Requiere autorización para cambiar la plantilla compartida; no aplicar en producción. Verificar en navegador real con una nueva cuenta QA (buzón autorizado): el GET no consume el token, Confirmar correo realiza POST único; mostrar éxito solo si el servidor confirma y revoca exclusivamente la sesión transitoria. Reintento, hash inválido o ya consumido no dan éxito ficticio. Verificar otras rutas y que una cuenta normal sigue recibiendo ConfirmationURL. El callback no persiste ni reenvía tokens; no configurar SMTP, OAuth, Site URL ni la lista de URLs de ningún proyecto distinto de Pruebas. El despliegue QA mantiene los cobros y planes de pago desactivados para cuentas normales.
