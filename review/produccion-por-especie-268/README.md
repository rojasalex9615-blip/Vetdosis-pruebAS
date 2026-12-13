# Producción por especie

Base local de la PR #268, `25877c3`. Las capturas de [Inicio](inicio.png), [Producción](produccion.png) y [Aves](aves.png) usan una cuenta ficticia en Flutter a 390 dp. El perfil de prueba solo tiene rol.

## Comprobación funcional

1. Entrar en Producción y elegir la especie. El botón de calculadoras abre el directorio completo. La actividad filtra resultados y se mantienen las restricciones de acceso. En Peces, las herramientas que usan tablas por especie piden el pez cuando se entra desde Todas.
2. Con una cuenta MVZ o administradora, crear una granja en el panel. Consultar el espacio personal y otra clínica. Volver a la primera clínica y comprobar que cada grupo y veterinario conserva su directorio.
3. Con la granja seleccionada, crear un lote o asignar un lote propio sin granja. La asignación es permanente. Verificar que inventario, eventos y capturas correspondan a los lotes de la granja elegida. La opción Todos los lotes del espacio conserva el acceso compartido autorizado.
4. En Aves se reutiliza el registro avícola compartido. Mis granjas muestra las granjas activas creadas por la cuenta. Los permisos existentes de casetas, sanidad y parvadas se conservan.

## Integración pendiente

La propuesta [production_farm_registry.sql](../../supabase/proposed/production_farm_registry.sql) requiere el esquema de lotes 15K y el de granjas avícolas 22. Revisar y probar en Supabase Pruebas antes del despliegue. La prueba local de PostgreSQL utilizó dependencias simuladas de autenticación, roles y recibos. Los lotes históricos conservan sus datos. Equinos permite registrar granjas, pero sigue sin catálogo de lotes.

Sin despliegue, revisión externa ni prueba en teléfono físico.
