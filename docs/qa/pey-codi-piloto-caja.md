# Pey CoDi · piloto de Caja (#189)
 
Este borrador prepara el adaptador de servidor y lo prueba con transporte y
notificación ficticios. **No hay endpoint desplegado, alta de cuenta, secreto,
botón de cobro, notificación registrada ni dinero real.** La [referencia de
Pey](https://docs.pey.mx/docs/api/codi-api/) solo publica entorno real; el
piloto sin dinero debe simularse localmente, no apuntar a api.pey.mx.

## Contrato verificado contra la documentación
- [Crear QR](https://docs.pey.mx/docs/api/create-qr/): importe fijo en MXN,
  referencia numérica, cuenta explícita, caducidad de diez minutos. Se devuelve
  la cadena para visualizar el QR y el identificador para cotejar.
- [Autenticación](https://docs.pey.mx/docs/webhooks/introduction/): usar el SDK
  oficial Standard Webhooks con el cuerpo sin procesar y el secreto configurado
  solo en servidor. El test inyecta un verificador ficticio, no prueba el SDK.
- [Cobro QR](https://docs.pey.mx/docs/webhooks/codi/qr/): el mismo QR admite más
  de una transferencia; distinguir reentrega de un segundo pago. Cotejar cuenta,
  identificador de API, QR, referencia e importe. No confiar en pantalla de retorno.

## Cableado pendiente para simulación en Caja
1. Confirmar contrato instalado de la clínica de prueba. La venta existente
   entra por Caja; reutilizar acceso de clínica y permiso sales.collect. Leer
   saldo, estado de reversión y moneda en servidor. Reservar un intento por
   importe y venta con identificador opaco, sin nombres, notas clínicas ni
   datos de tarjeta. Impedir intentos concurrentes. Mantener manual intacto.
2. Registrar el identificador del QR y su vencimiento en estado pendiente.
   Ante timeout, mantener intento indeterminado y no emitir otro sin resolverlo.
   No equivale a «pagado».
3. En una sola transacción de base de datos, verificar reglas e invariantes y
   deduplicar por cuenta+transactionId. Un segundo pago real, una venta ya
   conciliada/revertida o una discrepancia van a revisión, no a un segundo
   asiento. No registrar ventas, reactivar una venta ni mover inventario.
   `pay_report` usa permisos y actor de sesión; no invocarlo como un
   webhook sin usuario. Preparar un contrato interno separado y auditado, sin
   quitar las guardas existentes de `pay_report` o `pay_reconcile`.
4. Probar con ventas completamente ficticias y un proveedor simulado; nunca
   ofrecer un QR de banco en ese modo. Mantener cerrada toda ruta de activación
   real hasta definir la cuenta, la custodia de secretos, las pruebas y su
   autorización. Revisar aparte si además se necesitan enlaces de pago.
 
Pruebas del adaptador: `node --test supabase/tests/pey_codi.test.mjs`.

## Ensayo local ejecutable

El piloto autónomo de `tools/pey-caja-qa/` no forma parte de Flutter ni de
las Edge Functions. Arranca solo en la interfaz local y usa una venta ficticia
de **150,25 MXN**, sin clientes, inventario, sesión de clínica ni conexión a
Supabase. El QR dice «NO VÁLIDO PARA COBRO» y no contiene datos de un banco.
Usa Node 24; no instala paquetes para ejecutar el piloto.

```sh
node tools/pey-caja-qa/server.mjs
# Abrir http://127.0.0.1:9108
node --test supabase/tests/pey_codi.test.mjs supabase/tests/pey_caja_qa.test.mjs
```

Generar QR deja la venta pendiente; enviar un importe distinto abre una
revisión sin abonar; confirmar el importe exacto deja un solo abono; reenviar
el mismo evento conserva ese único abono. Una segunda transferencia distinta
va a revisión. El comprobante y el estado se aplican atómicamente. Se comprueba
también reintento simultáneo, revocación de una venta ficticia, vencimiento,
firma local incorrecta y persistencia de la deduplicación al reabrir SQLite.
La firma de prueba es efímera y no sustituye el verificador de Pey.

**Para acoplarlo a la app:** la función de Caja que materializa una venta
también registra sus efectos contables y de inventario. No reutilizar esa
venta como si fuera una orden pendiente, ni llamar al RPC de referencias
manuales como webhook. Primero se necesita un intento previo al asiento o
una orden cobrable con saldo, con permisos de la clínica y confirmación
atómica; luego el botón y la lectura del estado en Flutter. Nada se modifica
en el circuito actual de Caja, y Stripe sigue fuera de alcance.

## Estado pendiente en Caja (candidato, sin habilitar)

Ahora el código Flutter ofrece **Dejar pendiente de pago** únicamente en una
compilación de depuración con `VETDOSIS_PENDING_PAYMENT_QA=true` y cuando el
servidor habilita explícitamente un servicio ficticio para esa clínica. Caja
exige elegir Transferencia y revisar una unidad de ese servicio con el precio
vigente. La solicitud tiene referencia propia y vence en diez minutos.
Actualizar o volver a entrar al mismo turno recupera el estado desde el
servidor. No se emite un QR desde Flutter ni se crea una venta, abono, crédito
o movimiento de existencias con esta acción.

La propuesta SQL `14Q_caja_pending_payment_qa.sql` queda sin desplegar y sin
activación. Revalida turno, actor, permisos, acceso beta, servicio, versión e
importe. Separa e identifica la solicitud de la venta, conserva el mismo
resultado al reintentar y no admite dos solicitudes activas en el turno. El
ensayo de PostgreSQL usa una base desechable con un contrato mínimo
(`cash_pending_qa_fixture.sql` → SQL propuesto → `cash_pending_qa_checks.sql`).
No cargar esas fixtures en un proyecto Supabase existente. La prueba Flutter
`test/cash_pending_qa_test.dart` cubre el botón y la recuperación con repositorio
ficticio; la compilación normal no llama a esta operación.

El paso posterior es conectar ambos extremos con un proveedor simulado y
confirmar la creación atómica de una venta ficticia en un entorno aislado.
El simulador web sigue separado, y no se instala ningún verificador real de
Pey ni se toca Stripe.

## Prueba integrada de Caja e inventario ficticio

`14R_pey_caja_mock_finalize.sql` enlaza el intento creado por la función de
Caja de 14Q con un QR falso y una confirmación validada por un verificador de
prueba. Solo funciona con identidad de banco y credencial ficticias, en un
esquema desechable. La confirmación válida publica, dentro de la misma
transacción, un recibo, una venta ficticia y el decremento de una unidad del
inventario de prueba. Si falla el asiento, todo se revierte. La reentrega no
vuelve a descontar. Un importe distinto, una segunda transferencia distinta,
turno cerrado, vencimiento o falta de unidades quedan sin venta, con un motivo
para revisión. La notificación no toca las tablas reales de ventas o stock.

Para reproducir con Node 24 y PostgreSQL aislado en PGlite, instalar
`@electric-sql/pglite@0.3.15` en un directorio de pruebas y pasar la ruta de su
módulo ESM a `VETDOSIS_PGLITE_MODULE`. Ejecutar
`node --test tools/pey-caja-qa/simulated-checkout.test.mjs`. El simulador no
se conecta con un banco ni con Supabase remoto. No desplegar 14R: aún falta
decidir la reserva/conciliación de stock real y conectar solo luego un
proveedor configurado y autorizado.
