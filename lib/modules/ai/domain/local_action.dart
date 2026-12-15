import '../../operations/domain/appointment_draft.dart';

enum LocalTarget {
  patients('Pacientes', 'Buscar paciente'),
  agenda('Agenda', 'Consultar agenda'),
  book('Agenda', 'Preparar cita'),
  reminder('Agenda', 'Preparar recordatorio'),
  reference('Vademécum', 'Buscar principio activo'),
  brand('Vademécum', 'Buscar marca'),
  calculations('Cálculos', 'Elegir calculadora');

  const LocalTarget(this.route, this.label);
  final String route, label;
}

/// Commands are matched on the user's input only. Results are always opened
/// for review, never selected automatically or interpreted as prescriptions.
class LocalAction {
  const LocalAction(this.target, {this.query = '', this.day, this.appointment});
  final AppointmentDraft? appointment;
  final LocalTarget target;
  final String query;
  final DateTime? day;

  static final _patient = RegExp(
    r'^(?:busca[r]?|abre|abrir|ver)\s+(?:al?\s+|el\s+)?(?:pacientes?|expediente)(?:\s+de)?(?:\s*:\s*|\s+|$)(.*)$',
    caseSensitive: false,
  );
  static final _agenda = RegExp(
    r'^(?:(?:abre|abrir|consulta|muestra|ver|busca[r]?)\s+)?(?:(?:la|mi|las|mis)\s+)?(?:agenda|citas?)(?:\s+de)?(?:\s*:\s*|\s+|$)(.*)$',
    caseSensitive: false,
  );
  static final _catalog = RegExp(
    r'^(?:(?:abre|abrir|consulta|busca[r]?)\s+)?(?:(?:en )?(?:el )?)?(vadem[eé]cum|medicamento|principio activo|marca|producto comercial)(?:\s*:\s*|\s+|$)(.*)$',
    caseSensitive: false,
  );
  static final _suffix = RegExp(
    r'^busca[r]?\s+(.+?)\s+en (?:el )?vadem[eé]cum$',
    caseSensitive: false,
  );
  static final _calculations = RegExp(
    r'^(?:(?:abre|abrir|ver|muestra)\s+)?(?:(?:las?|una)\s+)?(?:calculadoras?|c[aá]lculos)(?: de dosis)?$',
    caseSensitive: false,
  );
  static LocalAction? parse(String input, {DateTime? now}) {
    final text = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty) return null;
    if (_calculations.hasMatch(text)) {
      return const LocalAction(LocalTarget.calculations);
    }
    final patient = _patient.firstMatch(text);
    if (patient != null) {
      return LocalAction(LocalTarget.patients, query: patient[1]!.trim());
    }
    final draft = AppointmentDraft.parse(text, now ?? DateTime.now());
    if (draft != null) return LocalAction(LocalTarget.book, appointment: draft);
    final notice = RegExp(
      r'^(?:(?:prepara|crea|redacta) )?(?:un )?recordatorio(?: de cita)?(?: para | de |: ?|$)(.*)$',
      caseSensitive: false,
    ).firstMatch(text);
    if (notice != null) {
      return LocalAction(LocalTarget.reminder, query: notice[1]!.trim());
    }
    final agenda = _agenda.firstMatch(text);
    if (agenda != null) {
      final q = agenda[1]!.trim();
      final date = now ?? DateTime.now();
      final offset = switch (q.toLowerCase()) {
        'hoy' => 0,
        'mañana' || 'manana' => 1,
        _ => null,
      };
      return LocalAction(
        LocalTarget.agenda,
        query: offset == null ? q : '',
        day: offset == null
            ? null
            : DateTime(date.year, date.month, date.day + offset),
      );
    }
    final catalog = _catalog.firstMatch(text);
    if (catalog != null) {
      return LocalAction(
        ['marca', 'producto comercial'].contains(catalog[1]!.toLowerCase())
            ? LocalTarget.brand
            : LocalTarget.reference,
        query: catalog[2]!.trim(),
      );
    }
    final suffix = _suffix.firstMatch(text);
    if (suffix != null) {
      return LocalAction(LocalTarget.reference, query: suffix[1]!.trim());
    }
    return null;
  }
}
