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
