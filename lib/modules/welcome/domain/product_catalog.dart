/// Commercial copy transcribed from Muse's public-site source, commit 8b0ae6e.
/// It does not grant access or publish a payment-provider price.
const productCatalogSource = 'web/public-site-initial@8b0ae6e';

// Informational copy aligned with the QA preview; these are not grants.
const launchTrialNotice =
    'Próximamente: 15 días de prueba para Individual Completo y Clínica; '
    '30 días para las primeras 50 activaciones de prueba. Sin tarjeta ni '
    'cobro automático. Al terminar, conserva el plan Gratis si no contratas.';
const freePlanSummary =
    'Acceso básico según permisos, hasta 50 pacientes de prueba y '
    '250 MiB de archivos. Uso individual, sin equipo compartido.';

class LaunchOffer {
  const LaunchOffer(
    this.code,
    this.name,
    this.launchPesos,
    this.regularPesos,
    this.features,
  );
  final String code, name;
  final int launchPesos, regularPesos;
  int get launchAnnualPesos => launchPesos * 10;
  int get regularAnnualPesos => regularPesos * 10;
  final List<String> features;
}

const launchOffers = [
  LaunchOffer('individual', 'Individual', 50, 99, [
    'Calculadoras de dosis, agenda y citas, vademécum y escáneres',
    'Pacientes y expediente: hasta 500',
    'Una de las tres áreas de trabajo a elegir · 1 GB de archivos',
    'Panel de clínica básico; para un veterinario sin equipo',
    'Extensiones anunciadas: +500 pacientes \$30 · +1 GB \$30 · área extra \$50',
    'También se prepara un paquete de segunda área y +1 GB (precio por confirmar)',
  ]),
  LaunchOffer('individual_complete', 'Individual Completo', 100, 199, [
    'Todo lo del Individual',
    'Pequeñas especies, Exóticos y Producción',
    'Hospitalización, estadísticas y comparación mes a mes',
    'Respaldo de tu clínica · hasta 5,000 pacientes · 2 GB de archivos',
    'Para un veterinario sin equipo compartido',
    'Extensión prevista: almacenamiento adicional (+1 GB)',
  ]),
  LaunchOffer('clinic', 'Clínica', 300, 499, [
    'Todo lo del Individual Completo',
    'Equipo con roles e invitaciones',
    'Panel de clínica completo y estadísticas avanzadas',
    'Asistente de IA en revisión técnica; consumo con clave propia según proveedor',
  ]),
];
const comingSoonFeatures = <(String, String)>[
  (
    'Automatizaciones del asistente IA',
    'Automatizaciones para el trabajo diario, además del chat actual.',
  ),
  ('Pasarela de pagos', 'Cobros en línea desde VetDosis Pro.'),
  (
    'Pagos por transferencia',
    'Integraciones de pago y seguimiento de comprobantes.',
  ),
  ('Mensajes programados por WhatsApp', 'Recordatorios y avisos automáticos.'),
  (
    'Página online gratis',
    'Página de la clínica para sucursales y hospitales.',
  ),
  (
    'Planes por especialidad',
    'Opciones para hospitales y veterinarios individuales.',
  ),
];
