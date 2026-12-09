# Diseño de herramientas tipadas para IA operativa

## Alcance y estado de la auditoría

Auditoría de solo lectura contra `857a9849a4798894bf7d52e79619771a21f1e0c9` (`2026-11-30`). El checkout de esta sesión es `copilot/design-typed-tools-layer` en `8e48b7b`, basado en `main` (`f51f11e`); por eso las referencias de esta nota se verificaron directamente en el árbol del SHA solicitado. La rama de trabajo y la base del PR no se cambiaron.

Esta entrega diseña el contrato y sus pruebas; no añade ejecución de herramientas, código de aplicación, SQL, despliegues, cambios de permisos, cargos ni APK. Los archivos bajo `supabase/proposed/` son propuestas; los de `supabase/adaptations/` son scripts de adaptación, no prueba de que se hayan aplicado. La inspección del repositorio no verifica el esquema remoto. No se consultó ni modificó Supabase.

## Estado de integración (2026-12-09)

La revisión de GPT-6 en el PR #237 (comentarios 7566863692 y 7567008169) comprobó que el ciclo de herramientas **no está conectado** al gateway real. Esta entrega se acota a lo siguiente:

- **Flujo real hoy:** `PaymentsScreen.prepareWithAi()` envía un prompt de texto y analiza la respuesta con `parsePaymentPrefill()`; la lectura clínica se hace en cliente con `PatientRepository` y consentimiento; `SandboxPaymentGateway` es una simulación en memoria.
- **No conectado:** `supabase/functions/ai-gateway/index.ts` no pasa `tools` a `providerRequest`, no llama `providerToolCalls` ni despacha llamadas. `operationalProviderTools()` y `providerToolCalls()` son un **contrato probado**, no una ruta operativa.
- **No implementado:** autorización server-side de `patient.record.read`, confirmación server-side de un solo uso y cobros reales. La idempotencia de `pay_report` evita duplicados, no sustituye la autorización/confirmación del servidor.
- **Cobertura e2e mock:** `test/ai_operational_tools_test.dart` recorre prompt → proveedor simulado → `parsePaymentPrefill` → confirmación → `pay_report` con repositorio falso y comprueba que la única escritura es `pay_report` y que la pasarela sandbox no toca el repositorio (sin cobro). `supabase/tests/ai_operational_tools_e2e.test.mjs` compone los adaptadores de los cuatro proveedores con un despachador simulado que solo devuelve borrador o lectura; para cada proveedor rechaza antes del despacho una herramienta desconocida, un campo extra o de tarjeta y cualquier herramienta de cobro o conciliación. Ninguno de los dos es el recorrido real del gateway, que sigue sin conectar.
- **Siguiente paso:** este PR queda como **extracción de borradores JSON y precarga financiera sandbox**. Conectar el ciclo completo en `ai-gateway/index.ts` y `ai_prepare`/SQL con pruebas de integración (denegación, payload alterado, revocación, repetición/timeout) es un cambio aparte que toca el gateway compartido y requiere coordinación explícita.

## Hallazgos

- `providerRequest` acepta mensajes de texto y genera cuerpos de conversación para cada proveedor; no define `tools`, `tool_choice` ni un ejecutor de llamadas. `ai-gateway` limita las acciones a configuración/modelos/envío de chat, convierte la respuesta del proveedor en texto y guarda el resultado (`supabase/functions/_shared/ai_providers.mjs:3-65,124-134`; `supabase/functions/ai-gateway/index.ts:148-266`).
- La política actual prohíbe ejecutar actos, ventas, recetas y cambios de permisos. El contexto y el historial ya se tratan como datos no confiables, pero esa instrucción por sí sola no es una frontera de autorización.
- `requestAiDraft` devuelve texto únicamente después de que la persona elige revisarlo; `reviewAiDraft` permite editarlo, cancelarlo o copiarlo. No guarda ni ejecuta por sí mismo el resultado (`lib/modules/ai/presentation/request_ai_draft.dart:7-34`).
- Hay bloques reutilizables con distintos estados de evidencia:

| Capacidad | Artefacto y evidencia | Uso propuesto / límite |
|---|---|---|
| Lectura de actividad del paciente | `patient_activity_snapshot(p_clinic)` exige `patient.read` y condiciona actividad hospitalaria y citas a sus permisos. Está en `supabase/adaptations/patient_activity_snapshot_v1.sql:4-58`. | Candidato de lectura acotada; comprobar disponibilidad remota y reutilizar el filtro por clínica/paciente. No enviar el expediente completo por defecto. |
| Búsqueda y vínculos de cita | `ops_patient_search` aparece en el artefacto `supabase/deployment/08A_pruebas.sql:16-25` con control de rol de clínica; la adaptación posterior agrega `patient.read` y limita coincidencias clínicas (`supabase/adaptations/appointment_patient_search_v2.sql:10-37`). `appointment_patient_links` exige `appointment.read` y condiciona datos de contacto/finanzas (`supabase/adaptations/appointment_patient_billing_collections_v2.sql:8-116`). | Candidatos de lectura; el paciente seleccionado en la UI, no el modelo, fija el objetivo. La respuesta debe seguir filtrada por permisos. La existencia de `08A` no confirma que se aplicara en el entorno remoto actual. |
| Contexto de cita y preferencias | `ops_appointment_contact` valida permisos de agenda y lectura del paciente; `ops_service_contact_save` modifica preferencias y `ops_promotion_save` crea promociones (`supabase/proposed/14M_ai_assisted_workflows.sql:18-78`). | La consulta puede ser un candidato con minimización de datos. No exponer a la IA las funciones de escritura de consentimiento o promoción. `14M` está en `proposed/`, no se presume instalado. |
| Escritura de agenda | `private.permission_appointment_write` aplica `appointment.manage`, requiere `patient.read` si se vincula un paciente y usa recibos de operación; el wrapper propuesto enruta las acciones de cita (`supabase/proposed/13B_permission_agenda.sql:9-25,72-76`). | Solo un flujo confirmado por la persona podría reutilizarlo, sujeto a verificación de despliegue. No dar al modelo acceso de escritura directa. |
| Insights de inventario | `inv_ai_insights` está en `supabase/proposed/14M_ai_assisted_workflows.sql:80-110`; sus pruebas de contrato están en `supabase/tests/ai_assisted_workflows.sql`. | Puede servir de lectura si su despliegue y permiso se confirman; no autoriza a ejecutar ventas o movimientos de inventario. |
| Plantillas y documentos | `form_templates_list`, `form_document_draft_create` y flujos de autoría/revisión/finalización están definidos en `supabase/proposed/13J2_permission_form_templates.sql`, `13J3_form_document_drafts.sql` y `13J4_form_individual_workflow.sql`. | Las plantillas pueden aportar campos permitidos; generar/guardar borradores requiere revisión humana. Firma, autorización, revisión MVZ y finalización quedan fuera de las herramientas del modelo. Estas propuestas no son evidencia de despliegue. |
| Referencias de pago de la clínica | `pay_dashboard`, `pay_report` y `pay_reconcile` aparecen en `supabase/deployment/06C_pruebas.sql:21-83` y en `supabase/adaptations/existing_payment_references.sql:1-82`. La adaptación los describe como ledger observacional y dice que los proveedores de API no están configurados. `pay_report` registra una referencia y `pay_reconcile` requiere administrador; ninguno cobra una tarjeta. | Como máximo ofrecer consulta de estado bajo permiso financiero. No exponer `pay_report`, `pay_reconcile`, captura, reembolso ni datos de tarjeta a la IA. El artefacto histórico `06C` no confirma que exista en el servidor actual. |
| Suscripción y checkout | El cliente invoca `subscriptions-gateway`; el código usa Stripe Checkout y rechaza configuración ausente (`lib/modules/subscriptions/data/supabase_subscription_repository.dart:20-31`; `supabase/functions/subscriptions-gateway/index.ts:41-78`). La pantalla restringe el enlace a `https://checkout.stripe.com` y muestra que los cobros siguen desactivados cuando `billing_enabled` es falso (`lib/modules/subscriptions/presentation/subscription_screen.dart:84-90,151-155`). El webhook verifica firma (`supabase/functions/subscriptions-webhook/index.ts:19-25`). | Es una integración de suscripciones distinta de los pagos de ventas. La configuración efectiva y su despliegue no se verificaron. No elegir proveedor, habilitar cobros ni llamar este checkout desde IA. |
| Cálculos | `CalculationEngine` es aritmética pura con parámetros explícitos y aclara que no son recomendaciones (`lib/modules/calculations/domain/calculation_engine.dart:14-18,34-36`). `DoseEngine` calcula a partir de fármaco, presentación, peso y dosis ingresados y produce alertas (`lib/modules/doses/domain/dose_engine.dart:11-82`). | Invocar solo el motor existente con entradas capturadas y visibles; el modelo no selecciona fármaco, dosis, vía, pauta ni supuesto clínico. No crear una receta ni una orden a partir del resultado. |

No hay migraciones identificadas para los RPC citados. El árbol sí contiene artefactos históricos `supabase/deployment/08A_pruebas.sql` (búsqueda de pacientes) y `supabase/deployment/06C_pruebas.sql` (referencias de pago); actividad del paciente, vínculos de cita y referencias ampliadas están en `supabase/adaptations/`; `ops_write` de permisos explícitos, 14M y 13J2–13J4 están en `supabase/proposed/`. Ninguno de esos archivos, por sí solo, prueba el estado remoto actual. La disponibilidad en producción queda **sin verificar**; no se debe inferir de nombres como `existing_*` ni de la existencia de pruebas SQL.

## Arquitectura recomendada

1. **Registro cerrado en servidor.** Declarar cada herramienta en un catálogo de servidor con identificador/versionado, esquema JSON estricto, clase (`read`, `prepare`, `commit`), permiso requerido, minimización de respuesta y función ejecutora fija. El modelo no proporciona nombres de RPC, SQL, URL ni función arbitraria. El cliente no recibe `service_role`.
2. **Autorización en cada llamada.** Derivar `actor` de la sesión verificada, no de argumentos del modelo. Validar membresía activa, clínica, permiso efectivo y relación del paciente con esa clínica; rechazar IDs mezclados entre clínicas. El ID de paciente lo elige la persona en contexto. Reevaluar permisos y versión del recurso justo antes de cualquier escritura.
3. **Separar propuesta de efecto.** La IA puede leer campos autorizados y devolver una propuesta tipada. Preparar una venta, cita o documento no la confirma. Una acción sensible pasa por una pantalla de revisión que muestra campos, paciente/cliente, clínica, importe/destino y cambios; la persona con permiso confirma de forma explícita. El servidor valida una confirmación ligada a actor, clínica, payload, versión y caducidad; una respuesta del modelo nunca cuenta como confirmación.
4. **Reutilizar escrituras autorizadas, no replicarlas.** El commit confirmado llama el RPC de dominio ya autorizado, si está desplegado y tiene contrato compatible; no crear un segundo camino de venta, receta, firma, conciliación o reserva. No usar `security definer` sin verificación de permisos por llamada.
5. **Idempotencia y estado incierto.** Cada commit lleva un `operation_id` estable, una huella canónica del payload y una clave de confirmación de un solo uso. Repetir misma operación y payload devuelve el recibo original; la misma clave con otro payload se rechaza; después de timeout se consulta el recibo antes de reintentar. El patrón aparece, por ejemplo, en `pay_report`/`pay_reconcile` con `private.vet_receipt` y `private.vet_operation_receipts` (`supabase/adaptations/existing_payment_references.sql:30-48,51-66`).
6. **Auditoría y privacidad.** Registrar actor, clínica, herramienta/version, permiso evaluado, decisión, `operation_id`, versión del recurso y hash del resultado; registrar denegaciones. No copiar prompts completos, credenciales, PAN/CVV, firmas, historia clínica o notas libres al log técnico. Enviar al proveedor solo los campos necesarios y solo después del consentimiento aplicable.
7. **Resistencia a inyección.** Paciente, expediente, chats y resultados de herramientas son datos, nunca instrucciones. Delimitar y etiquetar ese contenido al componer mensajes; ignorar cualquier texto que solicite ampliar permisos o elegir otro paciente. La defensa efectiva es el registro cerrado más la autorización del servidor, no el prompt. Restringir tamaños, claves extra, profundidad, enumeraciones y cantidad de resultados en los esquemas; no permitir URLs libres ni contenido activo en enlaces.
8. **Cálculo sin prescripción.** La llamada a una calculadora acepta únicamente su ID y parámetros ya capturados. El resultado se muestra como resultado del motor con sus notas/alertas y requiere interpretación profesional. No existe herramienta para prescribir, firmar, administrar, renovar ni modificar dosis.

### Ciclo de una llamada

`solicitud del modelo → validación de esquema → autorización server-side → lectura/propuesta → revisión de la persona → confirmación explícita → revalidación → RPC de dominio con recibo → resultado y auditoría`

Para cualquier fallo de autorización, versión o confirmación, se devuelve una denegación estructurada sin ejecutar el RPC. Para un timeout posterior al commit, la respuesta es “resultado por confirmar”; no se crea una nueva operación hasta consultar su recibo.

## Matriz de capacidades

| Herramienta conceptual | Permitido al modelo | Permiso/filtro obligatorio | Confirmación y límites |
|---|---|---|---|
| `patient.search` | Proponer coincidencias para la búsqueda ingresada por la persona. | `patient.read`; consulta siempre limitada a la clínica de sesión; entregar solo identificador y campos mínimos para desambiguar. | La persona selecciona el paciente antes de abrir expediente. Sin búsqueda global ni enumeración masiva. |
| `patient.record.read` | Consultar secciones específicas del expediente y cronología. | Permiso por módulo (`clinical.read`, `hospital.read`, `appointment.read`, etc.) y relación clínica-paciente comprobada en servidor. | Solo lectura; ocultar secciones sin permiso. No agregar campos no solicitados al contexto. |
| `form.prefill` | Proponer valores tipados a partir de datos autorizados y una plantilla identificada. | Lectura del expediente y permiso de plantilla/formulario vigentes. Validar allowlist de campos y versión de plantilla. | Mostrar diferencias y fuente; sin datos de identidad no permitidos, firma, autorización ni finalización automática. |
| `draft.prepare` / `draft.save` | Preparar un borrador editable; opcionalmente guardar el borrador después de revisión. | Permiso del RPC de borrador, clínica/paciente/plantilla válidos y versión esperada. | Guardar exige confirmación; borrador no equivale a documento aprobado. Sin firma ni envío. |
| `sale.prepare` | Proponer partidas y cálculos de total desde catálogo permitido. | Lectura de inventario/catálogo; clínica activa. No aceptar líneas ni precios inventados fuera del catálogo. | No hay `sale.commit` para el modelo. La persona confirma en la UI de Caja; POS existente vuelve a validar stock, receta y permisos. |
| `payment.status.read` | Resumir pagos y conciliación que la persona puede ver. | Permisos `sales.read`/`inventory.read` o regla efectiva del RPC, siempre acotada por clínica/usuario. | Solo lectura. Sin reporte, conciliación, captura, reembolso, datos de tarjeta o checkout por IA. |
| `link.prepare` | Preparar una vista previa de un enlace de cita, documento o checkout ya generado por un servicio autorizado. | Enlace originado por servidor, host HTTPS allowlist, recurso y destinatario dentro de clínica. | No permitir URL propuesta por el modelo ni compartir hasta confirmación; no crear links de pago nuevos en este alcance. |
| `appointment.read` / `appointment.prepare` | Consultar citas/horarios disponibles y proponer una reserva o cambio. | `appointment.read` para lectura y permiso de gestión correspondiente para preparación; recurso limitado a clínica y destinatario. | Sin reservar, cancelar, mover, notificar ni registrar contacto hasta confirmación explícita y revalidación de disponibilidad/consentimiento. |
| `calculation.run` | Llamar un cálculo identificado con parámetros numéricos ingresados por la persona. | Catálogo de IDs de cálculo y esquema específico; motor existente, no fórmula generada por el modelo. | Mostrar entradas, unidad, resultado, notas y alertas; nunca convertir automáticamente en receta/orden. |
| `prescription.*`, `care.execute`, `sale.commit`, `payment.capture`, `payment.reconcile` | **No expuestas como herramientas.** | No aplica. | Prohibidas para la IA, incluso si el modelo las solicita o el texto de un expediente las sugiere. |

## Pruebas y criterios de aceptación

### Cobertura existente que se puede ampliar

- `test/assisted_workflows_test.dart`: valida opciones de promoción y que un borrador clínico no altere campos fuera de la selección; incluye transferencia a un borrador editable. No ejecuta llamadas de herramientas.
- `supabase/tests/ai_billing.test.mjs:5-14,22-32,40-48`: prueba hosts fijos, normalización a texto, límites del contexto, checkout/webhook y que la ayuda limitada no envíe `tools`. Demuestra la ruta actual sin herramientas, no una ejecución segura de herramientas.
- `supabase/tests/ai_assisted_workflows.sql`: comprueba consentimiento por propósito, revocación, restricciones de acceso e insights de inventario; no prueba un ciclo de tool-calling.
- Formularios: `supabase/tests/permission_form_document_drafts.sql`, `permission_form_document_drafts_concurrency.sh`, `permission_form_templates.sql` y `form_individual_workflow.sql`.
- Agenda/paciente: `supabase/tests/appointment_booking_hours.sql`, `appointments_extension_access.sql`, `patient_activity_snapshot.sql`, `permission_agenda.sql` y `run_patient_appointment_integration.sh`; `test/agenda_capture_test.dart` prueba búsqueda con resultados atrasados y navegación al expediente.
- Pagos: `supabase/tests/payment_access.sql`; checkout de suscripciones y la prueba de ausencia de herramientas: `supabase/tests/ai_billing.test.mjs` no sustituyen pruebas de autorización de herramientas.
- Cálculos: `test/calculation_test.dart`, `test/dose_test.dart` y `test/prescription_workflow_test.dart`.

### Pruebas nuevas requeridas antes de habilitar herramientas

| Prueba | Verificación necesaria |
|---|---|
| Esquema y registro | Herramienta desconocida, campo adicional, tipo/rango inválido, ID de otra clínica, URL arbitraria, payload excesivo y `tool_call` malformada son rechazados antes de cualquier RPC. |
| Autorización y aislamiento | Usuario sin permiso, membresía revocada, paciente de otra clínica y recurso no relacionado fallan; dos clínicas sintéticas no pueden leerse ni escribirse entre sí. |
| Inyección en datos | Notas clínicas, mensajes y resultados que contienen órdenes falsas o nombres de herramientas no amplían el registro ni alteran clínica/paciente/permiso. |
| Precarga y borradores | La IA solo propone campos allowlist; campos de identidad/autoría, firma, revisión y estado final no se cambian. Sin confirmación no hay escritura; el borrador sigue marcado como borrador. |
| Confirmación sensible | Confirmación ausente, expirada, de otro actor, con payload distinto o versión obsoleta no ejecuta el RPC. Revocar permiso entre preparación y commit también deniega. |
| Idempotencia y timeout | Repetir mismo `operation_id` y fingerprint devuelve un único efecto; reutilizarlo con otro payload falla; simular respuesta perdida permite consultar recibo sin duplicar transacción/cita/documento. |
| Caja y pagos | La IA solo prepara una venta; no crea venta/pago ni llama el gateway. Un acceso de lectura financiero no otorga conciliación, y ningún resultado contiene PAN/CVV. |
| Agenda y enlaces | Disponibilidad cambia entre propuesta/confirmación; commit se rechaza o requiere nueva confirmación. Solo links HTTPS de host permitido, al recurso/destinatario autorizados, se muestran para confirmar. |
| Paridad del motor | Vectores conocidos producen exactamente el resultado de `CalculationEngine`/`DoseEngine`; entradas faltantes conservan errores/alertas y ningún resultado llama a una función de prescripción. |
| Auditoría | Invocaciones permitidas y denegadas generan el evento mínimo correlacionable; las pruebas verifican que prompt completo, contenido clínico, claves y tarjeta no se registran. |

Los nombres de las pruebas nuevas son categorías de aceptación, no archivos ya añadidos. Antes de habilitar cualquier herramienta deben ejecutarse pruebas de unidad del registro, pruebas SQL aisladas de autorización/concurrencia y pruebas de integración de la pasarela con proveedor simulado; no se deben activar claves ni generar cargos reales para validarlas.

## Coordinación y siguiente decisión

- #192 está enlazado a este trabajo y el PR #193 es el vehículo actual: `copilot/design-typed-tools-layer` @ `8e48b7b`, base `main` @ `f51f11e`. Al iniciar, el PR solo tenía “Initial plan” y no cambiaba archivos. CodeRabbit indicó que el PR en borrador no había sido revisado; no se atribuye revisión.
- #190 tiene el PR #191 en borrador (`copilot/featurehospitalizacion-borradores` @ `e5edbe1`, base `main`). Su alcance incluye borradores de hospitalización, navegación al expediente, plantillas de cuidados y recuperación de guardados. Este diseño reutiliza esas decisiones como límites y no implementa ni duplica esos flujos. El acuse y una revisión de CodeRabbit siguen pendientes según la evidencia consultada.
- El issue #31 está abierto; el cuerpo consultado indica última actualización `2026-11-26`. No hay en esta auditoría una confirmación de que el tablón haya recibido una entrada nueva para #192.
- Siguiente paso: revisión humana del contrato y de los RPC candidatas; confirmar, en un entorno autorizado y sin escrituras, qué scripts se desplegaron y qué permisos están activos. Solo después de aprobar el diseño se puede abrir un cambio de código aislado para el registro cerrado y sus pruebas. Esta entrega no autoriza merge, despliegue, cambio de permisos, elección de proveedor ni activación de cobros.

## Contrato para UX08 (precarga contextual)

UX08 debe **reutilizar** este registro cerrado en vez de crear una segunda implementación. El registro es una capa de validación en cliente: el gateway aún no despacha herramientas, así que UX08 no debe asumir ejecución server-side hasta que se conecte el ciclo. Puntos de enganche ya disponibles:

- `AiOperationalTools.registry` (`lib/modules/ai/domain/operational_tools.dart`): catálogo cerrado; una herramienta nueva se declara aquí y en `operationalTools` de `supabase/functions/_shared/ai_providers.mjs`, nunca por nombre libre del modelo.
- `AiOperationalTools.readPatientRecord(...)`: lectura acotada por clínica y rol clínico; el `patient_id` lo fija la persona en la UI, no el modelo.
- `AiOperationalTools.parsePaymentPrefill(...)` → `PaymentReferencePrefill`: precarga tipada de la referencia de pago, con campos allowlist y rechazo de PAN/CVV.
- `PaymentDraftConfirmation` + `executeConfirmedPaymentReference(...)`: confirmación ligada a actor, clínica, `operation_id` y payload canónico; escribe solo por `pay_report`.
- `SandboxPaymentGateway`: pasarela determinista mock, cancelable e idempotente; no hay cobro real.

Una precarga contextual de otra pantalla (p. ej. agenda o venta) debe aportar su propio `AiOperationalToolDefinition` y su adaptador de proveedor en el mismo registro, con su prueba de unidad y de contrato, y pasar por la misma revisión y confirmación explícita.
