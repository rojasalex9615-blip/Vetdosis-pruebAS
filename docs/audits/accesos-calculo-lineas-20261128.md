# Accesos de cálculo y líneas de trabajo · 28 nov 2026

Base: beta/profesores-20261115, 4ff65d9. Rama: feat/accesos-calculo-lineas-trabajo-20261128. Esta ronda continúa el cierre anterior, sin acreditar todavía aceptación manual en teléfonos.

## Comportamiento

El botón flotante abre escáner, aritmética rápida, nombre comercial, principio activo y paciente/peso registrado. Solo ofrece acciones permitidas para la cuenta. Abrir y volver conserva la pantalla anterior; se revalida identidad y permiso al seleccionar.

El escáner conserva el texto original y propone únicamente valores explícitos de peso del paciente, mg/kg y concentración convertible de forma exacta. Envase, porcentajes, rangos y lecturas ambiguas no se convierten en dosis. La revisión exige confirmación antes de trasladar datos y no ejecuta un cálculo. Editar los datos importados exige confirmar otra vez. La ruta de peso registrado revalida acceso, vigencia e identidad del paciente antes de usarlo; no permite editar el peso registrado. Son operaciones de sesión: no equivalen a receta, aplicación ni guardado clínico. El historial bibliográfico por paciente implementado en PR 162 conserva su ruta y guardado explícito propios.

En Ajustes → Áreas de trabajo → Configurar líneas y apartados, administración activa u oculta pequeñas especies, producción y exóticos, y selecciona módulos y submódulos existentes. Los selectores y el menú respetan las áreas compartidas de la clínica; ocultar no elimina registros. Otras cuentas consultan según permisos. Sin configuración compartida disponible se identifican las preferencias locales del dispositivo. Esta ronda no crea módulos nuevos a partir de nombres ni modifica facultades de servidor.

## Verificación y alcance

Regresiones automatizadas de extracción conservadora, confirmación durante validación asíncrona, revocación de peso, menú por rol, conservación de pantalla y selección de áreas. Capturas de widgets con tipografía e iconos reales en 360 px claros y 320 px oscuros con texto ampliado 1.6: menú, revisión, operaciones y ajustes, sin desbordamientos. No son capturas del APK instalado ni acreditan cámara nativa.

Las ejecuciones manuales quedan para el final por indicación de Ale. CAL-04 y NAV-02 amplían la matriz a 48 casos; todas sus filas siguen Pendiente. Debe instalarse el APK final identificado por BUILD-INFO en los dos o más teléfonos disponibles, incluyendo lectura compartida y cambios de permisos. La beta no se considera aceptada solo por análisis, suite o compilación.
