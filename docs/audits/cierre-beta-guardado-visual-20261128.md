# Cierre de integración: Agenda, Pacientes y cálculos compartidos

Corte: 28 de noviembre de 2026. Base: beta/profesores-20261115, 3704000 (#161). Esta ronda prepara código y pruebas; la aceptación en teléfonos requiere registrar resultados en la matriz del piloto.

## Cambios visibles

- Agenda: fecha corta y horario de 24 horas, zona horaria legible, notas secundarias en gris y separación antes de Agendar cita. Resumen sin repetir el encabezado principal. La tarjeta conserva paciente, servicio, fecha, estado y responsable; las acciones, atención y detalles se despliegan cuando se necesitan.
- Pacientes: día y zona legibles, contexto secundario en gris y filtros de actividad/especie en una fila desplazable. Las etiquetas de campos permanecen arriba, incluyendo buscadores, y los buscadores principales conservan una pista interior.
- Inicio: existencias con rótulo de cuerpo y cantidad de título mediano, conservando notas grises y espacio antes del buscador.
- Gráfica de peso: recuperada la corrección de 73b59ab para coma decimal; también admite números históricos y excluye valores no finitos, cero y fechas inválidas. Las fechas visibles usan VetFormat.

Se renderizaron Agenda, Pacientes e Inicio en 360 px claro y 320 px oscuro con texto 1.6; se capturaron también las zonas concretas modificadas. Se cargaron Plus Jakarta Sans, VetIcons, MaterialIcons y sombras. No hubo excepciones de layout ni cargas pendientes. Son fixtures de prueba, no registros reales ni evidencia de instalación en Android.

## Guardado compartido

Ruta de la app: Pacientes → seleccionar paciente → Cálculos guardados por principio activo. El historial consulta los últimos 50 registros; al abrir un nuevo cálculo, la especie queda restringida a la del paciente mediante alias explícitos. Los nombres desconocidos no heredan pautas de otra especie. El peso se captura expresamente; guardar no crea una medición, receta, aplicación, diagnóstico ni cierre de atención.

La pantalla guarda por RPC. El servidor comprueba paciente/clínica, identidad profesional vigente y los permisos patient.read, clinical.read y dose.record. Este último es nuevo y requiere asignación explícita; no se concedió a ninguna cuenta por desplegar el código ni por su puesto. El servidor obtiene su propia fuente, contrasta la copia del APK y calcula los extremos numéricos; no acepta un resultado o autor escritos por el cliente. Una pauta en mL/kg sigue siendo volumen; solo una pauta en masa admite conversión mediante concentración. La cuenta lectora necesita los permisos clínicos correspondientes.

Cada registro conserva fuente completa, versión, pauta, especie elegida, peso, concentración, extremos exactos, identidad y nombre del autor y hora de servidor. Las cantidades se serializan como texto en los RPC para evitar pérdida por coma flotante del cliente. Son registros anexos: la app no edita ni borra cálculos pasados. Los reintentos conservan operación y las confirmaciones fallidas no se presentan como guardado compartido. Tras guardar se deshabilita una segunda emisión del mismo formulario.

El historial se limpia al pasar a segundo plano y se reconsulta al volver, al actualizar y cada 30 segundos. Una revocación impide nuevas lecturas/escrituras y una respuesta fallida retira los registros anteriores. El modo beta de solo lectura/exportación conserva consulta y no ofrece crear cálculos.

## Activación en Supabase Pruebas

Se adaptó el candidato histórico 22_dose_calculations.sql, descartando su autorización por rol y guardado local implícito. Se aplicó únicamente en wtrelwtztkddfktrfdpb. Se creó vet_dose_calculations con RLS, sin acceso directo de anon/authenticated, y dos endpoints autenticados que revalidan permisos. El guard de escritura beta y el snapshot previo de clínica se conservan; el respaldo añade esta tabla. Incluir los registros en el respaldo no implementa restauración integral desde la app ni sincronización clínica offline.

La comprobación posterior verificó tabla vacía, RLS activa, rechazo de escritura sin identidad, falta de EXECUTE para anon, ausencia de SELECT/INSERT directos para authenticated, helper anterior del respaldo inaccesible y permiso profesional explícito. No se crearon pacientes, miembros, verificaciones profesionales, concesiones ni cálculos clínicos de ejemplo en Pruebas.

Las 1,077 pautas del APK y la vista remota coinciden en todos sus campos: MD5 de id y JSON canónico, ordenados, 33b5a1c987e4f0b91da10a581e4657f7. Este hash sirve para igualdad de datos, no para firma criptográfica ni aprobación clínica. Una fuente cambiada requiere actualizar/revisar el catálogo antes de guardar; el APK no sincroniza futuras modificaciones automáticamente.

Advisors mantiene avisos informativos de RLS sin políticas y avisos de RPC SECURITY DEFINER autenticados. Son superficies intencionales de este contrato: tabla sin grants y endpoints con guard explícito, search_path vacío y EXECUTE revocado a PUBLIC/anon; los helpers privados permanecen cerrados. No se declara «Advisors sin avisos». Referencias de los avisos: https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy y https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable.

## Evidencia y ramas

El runner aislado run_dose_calculations.sh crea identidades y fuentes sintéticas exclusivamente en Docker. Comprueba cálculo del servidor, rangos, identidad del autor, fuente inmutable, especie del paciente, separación de clínicas, rechazo de acceso directo, segundo lector autorizado, recibos/reintentos, cambio de payload, revocación, modo beta de lectura/exportación y respaldo. Se añadió al CI de integración.

Las regresiones Flutter cubren adaptación RPC, rechazo de datos de otro contexto, fallo sin falsa confirmación, reintento sin duplicado, restricción de especie, limpieza del historial tras revocación, ventanas y navegación, además de coma decimal/valores históricos de la gráfica. El resultado de la suite completa y el commit final se registran en el PR.

El inventario ramas-cierre-beta-20261128.csv corta 168 referencias remotas antes de publicar esta rama: 52 puntas incluidas, 5 con historia compatible y 111 de otra historia. Esto clasifica ascendencia, no certifica equivalencia funcional de todas las ramas antiguas. Entre las cinco compatibles, la firma del fake de IA ya está corregida; se conserva la escala tipográfica posterior; las fuentes del handoff coinciden con el catálogo publicado; y el guardado/historial de la rama de vademécum se recupera con los controles de esta ronda. No se atribuye integración completa a esos commits por portar parte de sus archivos.

## Pendiente para abrir el grupo

Instalar el APK de esta ronda en dos teléfonos, asignar permisos legítimos a las cuentas de prueba y ejecutar los casos previos al grupo y los de las áreas incluidas. La matriz conserva sus ejecuciones manuales pendientes; se añade CAL-03 para este guardado. Las pruebas automatizadas no dan por aprobada una identidad profesional real, una sesión Android, Drive/cámara/PDF o toda la beta. El APK anterior 218033985 corresponde a #161 y no contiene la interfaz de esta ronda.
