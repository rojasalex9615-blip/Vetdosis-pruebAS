# Formatos digitales en la beta

En **Formatos → Configurar formatos de la clínica**, abre **Ver guía de llenado** para consultar los campos, las opciones y las cláusulas. La guía se genera a partir de la versión seleccionada y el membrete disponible. La clínica debe revisar y aprobar su copia para habilitar la captura. La aprobación de una plantilla y la firma del tutor son actos distintos.

## Abrir un expediente

- **Pacientes → Documentos → Llenar o consultar formatos** abre el expediente seleccionado.
- **Agenda → Paciente de la cita → Documentos** ofrece el mismo acceso si la cita tiene un expediente vinculado.
- **Hospitalización → Ficha de jaula → Formatos del paciente** utiliza el paciente de esa estancia.

En estas rutas el paciente queda fijo durante el llenado. Para elegir otro expediente se vuelve a la lista de pacientes. La entrada general de **Formatos** conserva el selector. La app requiere conexión y permisos. La lista por paciente filtra por identificador los documentos que el servidor ya permitió leer en la clínica activa. Los registros sin identificador no se atribuyen por nombre.

## Dónde consultar cada documento

| Plantilla | Consulta y seguimiento |
|---|---|
| Consentimiento general | Documentos del expediente |
| Sedación, anestesia y cirugía | Documentos del expediente. La hoja quirúrgica puede vincular un consentimiento firmado del mismo paciente |
| Consentimiento de eutanasia | Documentos del expediente. La constatación posterior y las correcciones se registran por separado |
| Solicitud de alta anticipada | Documentos del expediente. La solicitud no cierra la estancia |
| Consentimiento de ingreso hospitalario | Documentos del expediente. El ingreso y la asignación de jaula se gestionan en Hospitalización |
| Historia clínica | PDF en el expediente y seguimiento en Casos clínicos |
| Hoja quirúrgica y anestésica | PDF en el expediente y actuaciones posteriores en Casos clínicos |
| Valoración prequirúrgica, ASA y EKG | PDF en el expediente y seguimiento en Casos clínicos |

Los borradores, las acciones de revisión y las firmas dependen del flujo autorizado por el servidor. **Firmado · Ver PDF** recupera el original. Los anexos posteriores se consultan aparte. El Anexo 5 de Grupo I se mantiene como referencia en Receta.

## Comprobación antes de publicar

En un entorno de pruebas con la función forms-pdf actualizada, comprobar con dos pacientes homónimos la apertura desde las tres rutas, la reanudación de un borrador, la firma según el rol y la recuperación del PDF tras cerrar sesión. Verificar por separado la revocación de permisos, la persistencia de anexos y el cambio de clínica. Usar datos de prueba y comprobar el visor en teléfono.

## Membrete y emisión individual

En **Mi cuenta → Logo y membrete de la clínica**, el administrador con permiso de gestión puede completar la dirección, teléfono, correo, registro del establecimiento, nombre del MVZ a cargo y su cédula. También se puede acceder desde **Formatos** si la cuenta dispone del permiso de gestión del membrete. Estos datos son declarativos y quedan visibles para el equipo con acceso a la identidad de la clínica. No se verifican contra registros públicos. El logo admite PNG o JPEG de hasta 250 KB. Para guardar hay que revisar la vista previa.

Se conserva el contrato de configuración versionada de la clínica. El bloque de datos se guarda como líneas identificadas en el membrete imprimible y el texto previo sigue disponible. El límite conjunto es de 2000 caracteres. La opción de incluir el logo controla su impresión. Los cambios sirven como valores iniciales para nuevos documentos.

En el flujo individual, el PDF muestra la hora de preparación en UTC y las identidades correspondientes a la atención, elaboración y autorización. La persona autorizada para emitir revisa ese PDF, dibuja su firma personal y confirma. La hora de emisión se registra en el servidor. Desde **Formatos del paciente → Firmado → Ver constancia de emisión** se puede imprimir o compartir por separado la constancia con la firma, el identificador de emisión y la huella del PDF original. La cédula de quien emite se muestra si consta en su perfil profesional habilitado. Un emisor sin cédula propia no recibe la del responsable. No se añaden firmas retroactivamente.

### Publicación coordinada

El cambio requiere la migración propuesta `13J5_form_issuance.sql` después de 13J4, la función `forms-pdf` actualizada y el cliente Flutter correspondiente. Probar la actualización en un entorno aislado antes del despliegue. La migración retira la confirmación directa de 13J4 a las cuentas autenticadas. Un cliente anterior no podrá emitir mediante esa ruta y el cliente nuevo requiere la RPC con firma. La emisión de recetas y reportes conserva sus propios permisos y flujos.

Comprobar en teléfono la vista previa de logo y membrete, la captura de firma, la impresión del archivo original y la constancia. Verificar la lectura con otra cuenta autorizada y la denegación tras revocación. El ensayo local de PostgreSQL se ejecuta con `bash supabase/tests/run_form_individual_workflow.sh`.
