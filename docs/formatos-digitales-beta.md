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
