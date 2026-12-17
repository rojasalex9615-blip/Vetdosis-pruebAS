# Portal de VetDosis Pro

Portada Astro con mapa, guía ilustrada y acceso al cliente Flutter en `/app/`. Las imágenes de Inicio y Producción usan la cuenta ficticia de `review/produccion-por-especie-268`. La pantalla de dosis procede de `review/calculadoras-dosis-268` y el acceso de la compilación web de prueba. El logotipo usa el mismo PNG que la app.

Consulta [la guía de compilación](../docs/web-pruebas.md). Astro por sí solo no sirve la aplicación ni las descargas. El registro no contrata un plan.

## Sustituir la beta

1. Obtén las APK y el informe BUILD-INFO.json de una compilación autorizada del flujo de pruebas. Comprueba con apksigner la firma contra la huella de beta conocida, y con aapt el paquete, arquitectura, versión y Android mínimo.
2. Actualiza `src/android.json` con los metadatos verificados, tamaños en bytes y las ABI en el orden ARM64, ARMv7. Revisa el texto de compatibilidad.
3. Genera la web completa. El ensamblador compara cada APK con su huella antes de distribuirla en partes de 12 MiB. El navegador solo descarga la arquitectura elegida y verifica el SHA-256 del conjunto antes de ofrecer Guardar. No uses credenciales, enlaces privados de Drive ni llaves de firma en los recursos públicos.
4. Valida ambas descargas con el script de Node y verifica la instalación en dispositivos de prueba antes de ampliar el acceso.
