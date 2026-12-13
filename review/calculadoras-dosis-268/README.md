# Revisión de calculadoras de dosis

Capturas de widgets Flutter con el tema Neu claro a 360 × 800. Los agentes, indicaciones y pesos de las imágenes son ficticios. Las capturas muestran el contenido de los formularios de forma aislada.

| Pantalla | Uso previsto | Comprobación |
| --- | --- | --- |
| [Rápida](rapida.png) | Consulta puntual por especie y peso | Cuando existen varias pautas hay que seleccionar una. Para convertir de mg a mL se necesita la concentración en mg/mL. |
| [Comercial](comercial.png) | Cálculo proporcional a partir de la etiqueta de una presentación | La unidad manual comienza vacía. Cambiar la etiqueta invalida la confirmación. Las tablas por bandas requieren su propia regla. |
| [Principio activo](activo.png) | Comparar indicaciones, vías y fuentes | Al cambiar la pauta se descarta la concentración anterior. Una medición registrada pendiente de validación no produce un resultado. |

## Pendiente de revisión documental

La ficha `PARFARM-FEBECUR4-PORC-IND` contiene una cantidad en gramos asociada a un sobre. El texto incluye dos proporciones distintas. Se conserva para consulta y se bloquea el cálculo automático. Antes de habilitarlo hay que contrastar la unidad y las proporciones con la etiqueta original. La fuente local permanece intacta.

La comprobación de la interfaz, la aritmética y los cambios de datos no acredita la vigencia clínica de las referencias. Falta probar en teléfono físico.
