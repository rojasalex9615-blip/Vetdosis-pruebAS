# Analítica conectada de QA, 30 dic. 2026 UTC

Candidata aislada basada en #317 9069f27, reutiliza #295, #298 y el
contrato product_usage de Pruebas. No sustituye la APK pública, no toca main,
no activa cobros ni recogida de datos de usuarios reales.

- `VETDOSIS_USAGE_CONNECTED_QA` es falso por defecto. Solo beta con URL exacta
  de Pruebas; en web requiere HTTPS y host exacto vetdosis-registro-qa.pages.dev.
  Android requiere compilación explícita con el flag, no APK pública.
- La fábrica crea el servicio por sesión autenticada. Consentimiento voluntario,
  ligado a aviso y SHA-256; primera apertura en foreground al aceptar, sesión
  por 30 min, módulos enumerados, revocación durable; nunca pacientes, clínica,
  texto, dosis, ubicación o historial de navegación. Las instancias observadas
  no son instalaciones verificadas y no se mide duración.
- SQL propuesto, no migración automática: mantiene el interruptor global
  apagado y añade una puerta privada por UUID de cuenta sintética clasificada
  `test`, habilitación explícita y ventana máxima de dos horas. Aviso QA se
  almacena separado, no se publica en beta_privacy_notices. La condición se
  comprueba en cada RPC y sincroniza escrituras con el cierre. Los agregados
  públicos existentes permanecen no disponibles mientras la política global
  esté apagada. Rechaza usuarios externos y administradores.
- Antes de ensayo remoto: CI verde, comparar las cuatro definiciones actuales
  de las funciones con la propuesta base, revisar ACL, crear autorización
  temporal solo para cuenta sintética nominal, verificar cero datos previos,
  aviso QA explícito, fecha de expiración y cierre programado. No habilitar
  globalmente. No integrar con cobros.
- Ensayo de dispositivo: iniciar con captura desactivada; autorizar en Ajustes,
  verificar app_open, instancia y sesión; abrir Vademécum y Calculadora dos
  veces; observar deduplicación por día; retirar permiso, comprobar eliminación
  de presencia, instancias, sesiones, recibos y cohorte. Verificar que otra
  identidad sin allowlist ve no disponible, sin eventos. Al cerrar, deshabilitar
  la fila y borrar SOLO datos de prueba dentro del período de QA y constatar
  política global false. Mantener control de expiración aun ante desconexión.
- Producción: requiere revisión del aviso de privacidad, retención/purga
  automatizada, pruebas web/Android conectadas, clasificación y separación
  de cuentas de prueba, revisión y autorización independiente. No habilitar
  telemetría real ni afirmar que la beta distribuida ya la tiene.

## Refuerzo de privacidad candidato (1 ene. 2027)

Un RPC de retirada puede ser llamado aunque no haya aviso/grant vigente. La negativa sigue siendo idempotente y la retirada de un consentimiento previo elimina la telemetría incluso después del cierre; una cuenta que nunca tuvo autorización efectiva no debe crear una fila nueva. El flujo toma los locks de política/QA ya existentes, conserva las pruebas de revocación y añade negativa de cuenta externa, test sin allowlist y admin excluido, más negativa explícita de QA elegible. Esta revisión es una propuesta de código, no una migración sobre el proyecto existente: revisar y probar el reemplazo versionado de la función antes de habilitar permisos temporales. No reejecutar el CREATE TABLE del SQL original sobre la instalación existente.
