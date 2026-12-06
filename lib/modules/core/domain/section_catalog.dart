/// Destinations reuse the host routes; this catalog does not grant permissions.
class SectionGroup {
  const SectionGroup(
    this.title,
    this.pages, {
    this.planned = const [],
    this.area = 'core',
  });
  final String title;
  final List<String> pages;
  final List<String> planned;

  /// small, production o exotic. Las de core se ven siempre.
  final String area;
}

const sectionGroups = [
  SectionGroup('Atención y expedientes', [
    'Agenda',
    'Receta',
    'Formatos',
  ]),
  SectionGroup('Medicina clínica', [
    'Pacientes',
    'Hospitalización',
    'Urgencias y cuidados críticos',
    'Anestesia y analgesia',
    'Protocolos de la clínica',
  ]),
  SectionGroup('Medicamentos y herramientas', [
    'Cálculo rápido',
    'Vademécum',
    'Operaciones de dosis',
    'Cálculos clínicos',
    'Inventario',
    'Escanear producto',
  ]),
  SectionGroup('Producción animal', [
    'Producción y grandes especies',
    'Dashboard Pecuario',
  ], area: 'production'),
  SectionGroup('Exóticos y silvestres', [
    'Exóticos',
    'Dashboard Exóticos',
  ], area: 'exotic'),
  SectionGroup('Administración y finanzas', [
    'Caja',
    'Planeación financiera',
    'Servicios',
    'Proveedores',
    'Promociones',
    'Productividad y semana',
    'Control de RPBI',
  ], area: 'admin'),
  SectionGroup('Equipo y comunicación', [
    'Agenda telefónica',
    'Equipo y avisos',
    'Anuncios y avisos',
    'Pendientes del equipo',
    'Control de asistencia',
  ]),
  SectionGroup('Estadísticas y reportes', ['Estadísticas']),
  SectionGroup('Asistente IA', ['Asistente IA']),
  SectionGroup('Revisión de catálogos', ['Modo revisión']),
  SectionGroup('Cuenta y ajustes', [
    'Mi cuenta y clínicas',
    'Ajustes',
    'Respaldo',
    'Planes',
    'Producto y costos',
    'Inicio guiado',
    'Ayuda y soporte',
    'Información de la app',
  ]),
];

String normalizeSection(String value) {
  var result = value.toLowerCase().trim();
  const accents = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u'};
  for (final pair in accents.entries) {
    result = result.replaceAll(pair.key, pair.value);
  }
  return result;
}
