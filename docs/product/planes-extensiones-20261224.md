# Conciliación comercial: VetDosis Pro

Propuesta QA solicitada por Ale, 24 dic. No aplicada a Supabase, ni desplegada en Stripe.
Fuente: Muse web/public-site-initial @8b0ae6e, site/src/pages/index.astro; catálogos de interfaz existentes.

| Plan | Lanzamiento MXN/mes (primeros 100) | Regular MXN/mes | Áreas | Pacientes | Almacenamiento | Equipo |
|---|---:|---:|---:|---:|---:|---|
| Individual | 50 | 99 | 1 de 3 | 500 | 1 GB | No |
| Individual Completo | 100 | 199 | Las 3 | 5000 | 2 GB | No |
| Clínica | 300 | 499 | Las 3 | 50 000 (cap previo no publicado) | 10 GB (cap previo no publicado) | Sí |

Anual = 10 mensualidades según la interfaz. Se mantienen límites diarios de IA del servidor sin ampliar permisos profesionales; revisión del acceso específico a IA y hospital/estadísticas aparte. 
No se concede automáticamente promoción; precios de lanzamiento son referencia, requieren asignación atómica de los primeros 100 y términos confirmados.
Base de Pruebas encontrada: Individual antiguo regular $199 con 5000/2GB; Clínica $799. Sin pagos ni solicitudes; solo una concesión histórica Clínica caducada. No cambiar cuotas de beneficiarios históricos: propuesta aborta si hay grant Individual, solicitudes, pagos, precio publicado o recompensas activas.

## Extensiones confirmadas como opciones separadas y paquete

- Individual: área adicional a elección (+1 área: exactamente dos de pequeñas especies, exóticos y producción). Referencia Muse $50/mes.
- Individual y Completo: almacenamiento adicional de 1 GB, referencia Muse $30 (la tarifa aplicable a Completo todavía no se publicó).
- Individual: +500 pacientes $30 (ya figuraba en Muse, no se retira).
- Individual Plus: paquete área extra +1 GB. **Precio aún por definir.** Alternativo a los mismos dos componentes individuales; no se dobla beneficio ni cobro por el mismo componente. El extra de pacientes es independiente.
- Completo ya tiene las tres áreas; no puede comprar una cuarta ni una segunda ampliación de área.
- No cambiar equipo, autoridad profesional, uso de registros existentes ni permisos por comprar extensiones.

## Estado y pasos antes de activación

1. SQL propuesto reconcilia las tres filas, guarda tarifas promocionales como referencia y catálogo privado de extras sin publicar. Todas las filas de pago siguen `published=false`. Petición de interés de Completo tiene código propio y tipo personal, jamás se traduce al Individual antiguo.
2. Proyección sintética comprueba restricciones, áreas y cuotas. La proyección no es una concesión real de acceso. Antes de habilitar compras de extensiones, implementar y validar un ledger de extensiones ligado a suscripciones/invoices verificadas, vigencia/cancelación/renovación y idempotencia, más control de selección de áreas en servidor para todos los puntos de entrada y cuotas. El almacenamiento adicional no se aplica al contador sin grant válido; no borrar registros existentes por downgrade.
3. Confirmar precio del paquete, periodicidad y precio de almacenamiento en Completo, cantidad máxima/repetición y oferta de lanzamiento (no cobrar sin decisión y validación). Resolver tratamiento de cualquier beneficio histórico antes de aplicar propuesta en otro entorno.
4. Stripe sandbox: las Edge Functions no están instaladas en Pruebas. Desplegar solo tras verificar integración; probar checkout de los tres precios, facturas firmadas, cancelación/fallo/duplicado y no otorgar accesos por retorno de pantalla; no mezclar productos reales o claves live.
5. No publicar en main ni web oficial, ni habilitar cobros/activar el catálogo SQL o extensiones sin revisión posterior. El Hospital anunciado sigue futuro.
