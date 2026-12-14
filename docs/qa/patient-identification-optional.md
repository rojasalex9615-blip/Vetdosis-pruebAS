# Identificación opcional del paciente

El [cotejo de Muse Spark](https://github.com/rojasalex9615-blip/Vetdosis-pruebAS/issues/31#issuecomment-7379108501)
motivó esta propuesta, no constituye una obligación jurídica ni un formato confirmado.
Se agrega al **expediente existente**, no al alta del paciente: quien no tenga
folio, chip, placa, otra identificación, color o señas puede continuar igual.
No se cambia el contrato de alta ni se envían solicitudes a autoridades.

La pantalla está apagada por defecto (`VETDOSIS_PATIENT_IDENTIFICATION`). La
propuesta SQL se deja sin aplicar. Separa estos datos de la lista de pacientes
y requiere acceso vigente a la clínica y permisos propios de lectura
y edición del paciente. No se registran los valores en la bitácora.
La foto queda como un siguiente paso, utilizando la propuesta de almacenaje
privado 13X, no URLs públicas ni imágenes vigentes en formularios.
No automatiza registro oficial ni usa una longitud fija para registros o chips.
