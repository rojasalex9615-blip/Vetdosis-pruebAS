# VetDosis web de pruebas

Usa Flutter 3.47.6 y la rama de integración. El cliente exige sesión y conserva los permisos efectivos de cada usuario y clínica. Usar datos ficticios. Las alertas nativas y la burbuja externa pertenecen a Android.

## Compilar y validar

Configura `SUPABASE_TEST_PUBLISHABLE_KEY` con la clave pública del proyecto de Pruebas. El contenido de cualquier variable compilada en JavaScript es visible en el navegador. Nunca incluyas credenciales de administración, claves de IA ni tokens personales.

```sh
python3 scripts/web/build_test.py
node --test scripts/validation/test_web_startup.cjs
flutter test test/public_welcome_screen_test.dart test/auth_test.dart
python3 -m http.server 3000 --bind 127.0.0.1 --directory build/web
```

Abre http://127.0.0.1:3000/ para la prueba local. Verifica bienvenida, cambio de orientación, acceso con teclado y validación de campos. Comprueba también que una recarga completa conserva el arranque. CanvasKit se distribuye con la web. La autenticación necesita conexión.

## Antes de compartir

Sirve solo el contenido de `build/web` en la raíz de un origen HTTPS autorizado para pruebas, con soporte de `application/wasm`. Evita almacenar en caché de larga duración el HTML y el código de arranque. Permite esa URL exacta en las redirecciones de Supabase antes de probar confirmación de registro y recuperación de contraseña. Google se mantiene desactivado hasta validar el retorno web. Verifica el acceso con cuentas de prueba distintas y cierra sesión en dispositivos compartidos. La compilación no registra una versión beta ni aplica SQL.
