# Producción P0 — escenarios por espacio y actividad, primera entrega

Sesión Codex de #204/#205, identificada como frente «6.1 Sol» en el reparto #31 comentario 7468591012. Recepción 7468687864. Rama fix/production-personal-save-20261207 desde #217 `53cc62cc0fde8251111859b6777014292679ea86`, HEAD vigente verificado antes de crear el worktree. No se incorporan #218/#219 a esta candidata.

## Defectos reproducidos y cambio

Tres pruebas iniciales fallaban en la base: guardar inversión desde el directorio con membresía personal; el mismo recorrido con membresía clínica; historial Silo que incluía otra actividad.

- La fábrica creaba PorcinoInvestmentPanel sin repository/clinicId aunque ProductionMenu disponía de ambos. Ahora conserva esos parámetros bajo el permiso de Planeación financiera existente, sin ampliar roles o inventar un destino.
- Historiales de Silo/Espacio se limitan al título de actividad ya almacenado; Ventilación se limita a la etapa seleccionada ya almacenada. No se borra ni migra ningún registro. Registros sin esos metadatos no se asignan automáticamente a una actividad; su revisión queda pendiente.
- El historial está disponible al reabrir Inversión/Silo/Espacio/Ventilación sin fabricar un cálculo previo. Sin resultado actual, no se ofrece guardar ni actualizar un escenario con campos vacíos.
- Silo, Espacio y Ventilación ofrecen recuperación de entradas usando las referencias actuales de ese panel. Fase, peso, piso, clima y tabla deben existir en su contexto. Valores desconocidos no se sustituyen por una referencia por defecto.
- Sin repositorio o identificador de espacio no vacío, el resultado indica que el cálculo se perderá al salir y no ofrece un guardado ficticio. La fábrica de bandas tampoco fuerza clinicId! cuando no hay espacio.

Una membresía personal usa workspaceKind=personal y su clinicId real. El defecto de Inversión se reproduce con esa membresía; no demuestra que esta sea la causa concreta del reporte de Ale. No se inventan IDs, crean membresías ni relajan RLS.

## Evidencia ejecutada

`test/production_scenario_scope_test.dart`, 12 pruebas aprobadas:

- Seis recorridos reales de widgets desde ProductionMenu: personal/clínica a 320/360/390 dp, abrir Inversión, agregar concepto, guardar, salir del panel, reabrirlo vacío y consultar el historial. Sin resultado nuevo, la actualización queda oculta. Los controles se llevan a vista y se comprueba hit testing antes de pulsarlos.
- Silo: historial desde formulario vacío por actividad y recuperación de cantidades/fase; fase fuera de referencia rechazada sin reemplazar las entradas actuales.
- Ventilación: historial por etapa y recuperación de entradas; no aparece el escenario de otra etapa.
- Espacio: historial separado y recuperación de animales, peso y piso compatibles.
- Sin contexto: mensaje de cálculo de sesión y ausencia de guardar.
- Contrato de inventario: siete grupos; 34 entradas porcinas (10/6/11/6/1 por actividad), cinco etapas de ventilación y diez herramientas acuícolas por especie.

Repositorio simulado por espacio; el test verifica destino y operación de 48 caracteres, no JWT, RLS, llamadas reales de Supabase ni dispositivo. Las primeras pruebas estrechas necesitaron esperar la nueva geometría después del scroll antes de tocar; no se ocultaron advertencias de hit testing ni se atribuyó ese fallo del harness a la app.

Flutter 3.47.6, analyze sin incidencias. La batería completa está en curso al preparar el PR. No se modifican fórmulas, tablas numéricas, fuentes de dominio, catálogos ni el maestro clínico.

## Inventario y pendientes del encargo completo

| Grupo | Corte de esta entrega | Siguiente comprobación |
| --- | --- | --- |
| Bovinos | Grupo conservado; sin cambio de implementación | Lotes, genealogía, eventos, alta/edición/reapertura y permisos reales |
| Ovinos/caprinos | Grupo y actividades conservados | Persistencia y trazabilidad por especie; genealogía |
| Aves | Postura, engorda e incubación conservadas | Sanidad/calendario y contratos 22/23 en entorno aislado; no activados remotamente |
| Peces | Diez herramientas y referencias conservadas para cada especie | Registros de lote/ciclo/agua y guardado real; raciones sin fuente pendientes de evidencia |
| Abejas | Grupo conservado | Trazabilidad de colmena y registros; sin inventar parámetros |
| Porcinos | Primer bloque de escenarios corregido y probado con widgets | SQL/RLS personal y clínica, errores/reintento incierto, copia/actualización/versiones, guardado por herramienta, checklist 20 y UI completa |
| Equinos | Grupo conservado | Registros, genealogía y puentes clínicos; rutas compartidas requieren coordinación |

No se da por cerrado Producción ni el guardado específico del teléfono. Los escenarios calculados usan el repositorio existente de planes de la correspondiente área; no son movimientos de caja ni registros productivos reales. Las unidades locales y los registros remotos de granja son entidades distintas. El acceso a planes compartidos sigue las políticas existentes, sin prometer privacidad por herramienta o por autor dentro de la clínica.

No se modifica app.dart/main.dart, permisos, contratos SQL, motor de dosis, hospitalización/IA ni Exóticos. Sin merge, APK, migraciones remotas, despliegue, main/producción/v17.
