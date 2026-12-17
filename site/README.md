# Portal de VetDosis Pro

La portada Astro procede de la rama web/public-site-initial, revisión 8c24c3e. La raíz presenta el producto. El mapa vive en `/mapa/` y el cliente de Pruebas en `/app/`. La portada y el mapa ofrecen enlaces a `/app/?acceso=ingresar` y `/app/?acceso=registro`. Los dos usan el flujo de autenticación existente. Los planes son informativos y el registro no contrata un plan.

Consulta [la guía de compilación](../docs/web-pruebas.md) para generar el sitio completo. Para editar únicamente la presentación, usa `npm ci` y `npm run dev` dentro de esta carpeta. El servidor de desarrollo de Astro por sí solo no sirve la aplicación.
