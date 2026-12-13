# Grupo I: cotejo del formato original y de la captura
Fuente: [Anexo 5, página 1 (Grupo I)](../formatos-referencia/1-Formatos_de_control_y_registro_de_tratamientos_con_f_rmacos_categorizados_en_Grupo_I.pdf). La página 2 es Grupo II. Esta revisión no certifica vigencia ni homologación.

| Formato original, página 1 | VetDosis | Tratamiento |
| --- | --- | --- |
| 1–5: MVZ, cédula, clave de aprobación, periodo y firma | El corte de referencia ya tiene periodo; usa identidad y firma propias según el flujo de reportes. | No inferir la clave a partir de la cédula. Conservar las guardas. |
| 6–7: registro de la unidad, nombre, dirección, UPP | No se relacionan de forma comprobada con este corte. | No confundir número de unidad con registro sanitario o identificador interno. |
| 8(a–e): folio cuantificado, marca, registro sanitario, presentación, lote | La aplicación vincula versión/presentación, lote y receta; el reporte admite folio capturado cuando corresponde. | El folio y el registro sanitario son distintos; el padrón documental no completa una receta. |
| 8(f): unidades utilizadas | Cantidad y unidad realmente registradas en la aplicación. | No sumar envases y volumen ni convertir sin fuente. |
| 8(g–h): especie, fin zootécnico e identificación del animal o grupo | Existe el vínculo al paciente. | Su nombre no sustituye identificación oficial ni fin zootécnico. |
| 8(i–k): dosificación por tratamiento, duración y retiro | Existe el dato de aplicación individual; no equivale al tratamiento completo. | No deducir días o retiros de una toma ni poner cero por defecto. |
| 9: observaciones | El flujo conserva incidencias/correcciones y los pendientes al corte. | No sobrescribir entradas ni convertir incidentes en filas validadas. |

**Interfaz:** Expediente → Registro de medicación / Grupo I → Medicación, con paciente filtrado y elección del caso explícita. La guía de llenado se ofrece también en Receta → Reportes. El PDF/CSV/XLSX no oficial actual no cambia. No se crean registros/recetas ni se amplían roles por abrir la referencia.
