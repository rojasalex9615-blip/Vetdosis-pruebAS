# Puente experimental de acciones beta (candidato apagado)
Base #337. Independiente de ai-action-gateway-qa y ai-gateway. NO desplegar ni habilitar automáticamente.
- Cliente: VETDOSIS_AI_ACTION_BRIDGE_BETA=true; QA debe permanecer false (activar ambas deshabilita el puente). Este flag NO concede acceso.
- Servidor: VETDOSIS_AI_ACTION_BRIDGE_BETA_ENABLED=true exacto, después de autorización explícita, revisión de permisos y pruebas reales. Ausente o cualquier otro valor = 403.
- Solo intención canónica; ni texto original, nombre, fecha, consulta, historial, registro, datos clínicos, dosis ni recetas viajan al proveedor. Chat conserva la intención genérica; no hay una decisión clínica ni se simula ejecución.
- Usa JWT, beta_access_check, ai_prepare/claim/finish/read, revalidación de credencial y permiso existentes; no relajar ni reemplazar los endpoints. Consentimiento de envío explícito por solicitud; confirmación de abrir separada. Guardado de alta/cita depende exclusivamente del formulario local, revisión y permisos del servidor.
- Rechazos, errores, JSON extra, códigos distintos y replay sin propuesta no abren nada. Las rutas locales siguen disponibles.
- Antes de cualquier rollout: validar configuración efectiva del proyecto, autorización de proveedor/clave y cuota con cuenta sintética, validación e2e de rechazo/revocación/cancelación y comprobación de datos en red; no usar clientes reales. Revisar auditoría y política de datos, aprobar despliegue por separado; rollback apagar flags servidor/cliente.
- CI usa proveedores ficticios. Pruebas reales externas pendientes.
