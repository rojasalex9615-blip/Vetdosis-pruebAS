# Correcciones de la candidata nativa del 11 de diciembre

Base inmutable: `8b12b62c5a79b5c9c182a02f71680359a6a95f6e`, APK 0.1.0 / 219130363.
Reproducción anterior: Pixel 8 físico, Android 14, TestMu, sesión `193b361f-bd31-4e9e-be78-6b606c1f5429`.

[Informe con pasos y capturas en #31](https://github.com/rojasalex9615-blip/Vetdosis-pruebAS/issues/31#issuecomment-7665517471).
[50 capturas originales del ANTES](https://drive.google.com/file/d/1TwiiWEZBg5Qo1nxjdRS_lwdg2lsUhlce/view).

## Cambios

- Bloquear cálculo por principio activo cuando falta la unidad original. D178/Conejo/Enrofloxacino ya no autoriza 10–20 mg para 2 kg por inferencia. No se alteró el catálogo: 49 pautas numéricas sin unidad quedan consultables pero bloqueadas; 408 cumplen el contrato actual.
- Indicar unidad/bibliografía incompleta en ficha, distinguir cálculo manual del precargado y mostrar carga real del catálogo.
- Resolver responsable de cita con integrantes y nombres de la clínica, sin exponer identificadores ni cambiar asignaciones guardadas.
- Abrir directamente el expediente solicitado desde la cita, sin anteponer el listado completo.
- Excluir pacientes sin taxón exótico reconocido antes de obtener sus registros relacionados. Especies sin clasificar requieren revisión en Pacientes; no se clasifican por el nombre del paciente.
- Contraste de ayudas en oscuro, acciones de Hospital apiladas en pantalla estrecha y retorno de Producción sin palabras partidas por otro botón.
- Cabecera compacta con acciones en una segunda fila; navegación compacta con iconos, semántica y tooltips. El rayo tiene espacio reservado fuera del área desplazable y conserva sus permisos y destinos.
- Buscador invalidado: elimina resultados antiguos y permite reabrir con el contexto vigente. Conserva comprobaciones de sesión, clínica y revisión de permisos; no certifica ni oculta la causa de las invalidaciones.

## Validación y límites

Pruebas nuevas: responsable sin nombre, alcance del repositorio real de Exóticos con HTTP simulado, expediente enfocado, D178 real en calculadora, Hospital a 320 dp/texto 200 %, contraste oscuro, cabecera/rayo compactos y recuperación de búsqueda tras refresco de autenticación.

Los scripts SQL propuestos tienen el mismo bloqueo de unidad y fixtures negativos. **No se aplicaron a ninguna base de datos ni se ejecutaron sus pruebas PostgreSQL aquí.** Requieren su revisión y despliegue independientes.

La nueva APK debe repetir los casos fallidos antes de considerarlos aprobados en teléfono. Las capturas enlazadas no muestran las correcciones. La recuperación nativa de borradores de cuidados continúa sin probar: la clínica de Pruebas no tenía tipos de procedimiento activos; no se habilitan ni se cambian permisos para esta corrección.

Sin merge ni despliegue de producción. La candidata se publicará aparte de `beta-apk`; CodeRabbit debe informar revisión real antes de integración.
