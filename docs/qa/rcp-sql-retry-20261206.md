# T12 — recibos RCP comprobados en PostgreSQL aislado

Sesión Codex de #204/#205/#214/#218. Rama qa/rcp-sql-retry-20261206, base #218 `6325c3f`. Recepción #31 comentario 7464676100. Solo pruebas SQL, runner, conexión al workflow de emergencia y documentación; ningún cambio a contratos propuestos o a la app.

## Ejecución

```sh
bash supabase/tests/run_emergency_retry.sh
```

PostgreSQL 17 Alpine efímero mediante Docker, sin red ni puertos publicados. El runner carga esquemas existentes, el contrato `supabase/proposed/emergency_events.sql` sin modificar y el test de emergencia existente. Usa usuarios, clínicas, permisos y casos ficticios. No consulta variables de Supabase ni usa conexiones a proyectos remotos. La trampa de salida elimina su contenedor y directorio temporal, también ante fallo.

El fixture propio deriva de la preparación de emergency_workflow.sql y se confirma únicamente en esta base efímera. La lista de carga no intercala tests de otros módulos, que pueden conservar fixtures con los mismos identificadores. `bootstrap.sql` simula auth.uid y roles: no valida JWT ni autentica a usuarios de Supabase.

## Resultados comprobados

1. Un intento SQL ejecuta emergency_event_append y se revierte. La siguiente conexión comprueba ausencia de evento, episodio, recibo y auditoría de ese intento.
2. Otra conexión ejecuta el mismo evento RCP y confirma la transacción. El resultado no se entrega como dato de aplicación; el fixture registra el ID esperado para la verificación posterior. Esa conexión termina.
3. Una conexión nueva repite dos veces la misma operación y payload. Ambas llamadas devuelven el ID confirmado.
4. Tras los reintentos existe exactamente un evento, un episodio, un recibo apuntando al evento y una entrada emergency_event_appended de auditoría. recorded_by conserva el actor autenticado ficticio original.
5. Reutilizar la operación cambiando payload, episodio o caso se rechaza como operation_payload_changed. El segundo caso tiene permisos válidos, por lo que no se confunde el rechazo de contexto con falta de acceso.
6. Un usuario de la clínica ficticia B no puede consultar ni reenviar el evento de A; un lector de A sin permiso de procedimiento tampoco puede escribir.
7. Tras revocar la autorización de cuidados del autor, ni siquiera el reintento idéntico puede recuperar el recibo mediante append. La comprobación de permisos precede al acceso al recibo.

El runner final termina con `RCP SQL retry checks passed`. La verificación final de datos confirma que los rechazos no aumentaron el número de eventos/recibos/auditorías.

## Qué cierra y qué queda pendiente

Esto sustituye la evidencia de un recibo meramente simulado por una comprobación del contrato SQL real del repositorio, **solo en PostgreSQL aislado**. La sesión nueva y la repetición después de commit están ejecutadas, no descritas como plan.

No se cortó una conexión HTTP/TCP durante el acuse. El descarte del resultado SQL no equivale a una caída real de transporte. No se prueba concurrencia inicial de dos escritores, JWT/PostgREST, estado del esquema desplegado, permisos de la cuenta de Ale, cifrado Android ni comportamiento en teléfono. La pérdida de respuesta después de commit en Supabase y la jornada integrada de 20 consultas/5 estancias siguen pendientes.

El workflow Emergency checks incorpora un job SQL independiente que llama este runner en sus disparadores existentes. La prueba local del runner pasó; no se atribuye un resultado CI hasta que exista su ejecución.

Sin aplicación remota de migraciones, cambios de permisos reales, merge, despliegue, APK ni cambios a main/producción/v17. No modifica #217 ni declara integrada esta entrega.
