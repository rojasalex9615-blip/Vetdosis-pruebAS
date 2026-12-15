/// A proposal only. Never resolves a patient or assigns a professional.
class AppointmentDraft {
  const AppointmentDraft({
    this.name = '',
    this.kind,
    this.notes,
    this.start,
    this.reminder = false,
    this.problem,
  });
  final String name;
  final String? kind, notes, problem;
  final DateTime? start;
  final bool reminder;

  static final _command = RegExp(
    r'^(?:por favor,? )?(?:quiero |necesito )?(?:ag[eé]nda(?:me|r)?|programa(?:me|r)?|prepara(?:me|r)?|crea(?:r)?) (?:una? )?(cita|revisi[oó]n|consulta|seguimiento|vacunaci[oó]n)(?: de (revisi[oó]n|consulta|seguimiento|vacunaci[oó]n))?(?: |$)(.*)$',
    caseSensitive: false,
  );
  static final _notice = RegExp(
    r'\b(?:y |con )(?:(?:prepara|agrega|crea|programa) )?(?:un )?recordatorio\b',
    caseSensitive: false,
  );
  static final _when = RegExp(
    r'\b(pasado ma[ñn]ana|ma[ñn]ana|hoy)(?: (?:a (?:las? )?)?(\d{1,2})(?::(\d{2}))? *(am|pm)?)?$',
    caseSensitive: false,
  );
  static AppointmentDraft? parse(String input, DateTime now) {
    final m = _command.firstMatch(input.replaceFirst(RegExp(r'[.!]+$'), ''));
    if (m == null) return null;
    final reason = (m[2] ?? m[1]!).toLowerCase();
    final kind = switch (reason) {
      'consulta' => 'consulta',
      'seguimiento' => 'seguimiento',
      'vacunación' || 'vacunacion' => 'vacunacion',
      _ => null,
    };
    final rest = m[3]!;
    final notice = _notice.firstMatch(rest);
    const invalid = AppointmentDraft(
      problem:
          'Revisa la fecha y la hora. Prueba con «Agenda una cita para Luna mañana a las 16:30».',
    );
    if (notice != null && notice.end != rest.length) return invalid;
    final body = rest.substring(0, notice?.start).trim();
    final when = _when.firstMatch(body);
    final name = body
        .substring(0, when?.start)
        .trim()
        .replaceFirst(RegExp(r'^(?:para|a|de) +', caseSensitive: false), '')
        .trim();
    if (name.isNotEmpty &&
            !RegExp(r"^[\p{L}][\p{L} .’'-]*$", unicode: true).hasMatch(name) ||
        RegExp(
          r'\b(hoy|ma[ñn]ana|lunes|martes|mi[eé]rcoles|jueves|viernes|s[aá]bado|domingo|recordatorio|a las|y luego)\b',
          caseSensitive: false,
        ).hasMatch(name)) {
      return invalid;
    }
    DateTime? start;
    if (when != null) {
      if (when[2] == null) return invalid;
      final day = when[1]!.toLowerCase();
      final date = DateTime(
        now.year,
        now.month,
        now.day +
            (day == 'hoy'
                ? 0
                : day.startsWith('pasado')
                ? 2
                : 1),
      );
      var hour = int.parse(when[2]!);
      final minute = int.parse(when[3] ?? '0');
      final suffix = when[4]?.toLowerCase();
      if (minute > 59 ||
          hour > 23 ||
          suffix != null && (hour < 1 || hour > 12)) {
        return invalid;
      }
      if (suffix != null) hour = hour % 12 + (suffix == 'pm' ? 12 : 0);
      start = DateTime(date.year, date.month, date.day, hour, minute);
      if (start.hour != hour || start.minute != minute || !start.isAfter(now)) {
        return invalid;
      }
    }
    return AppointmentDraft(
      name: name,
      start: start,
      kind: kind,
      notes: reason == 'revisión' || reason == 'revision' ? 'Revisión' : null,
      reminder: notice != null,
    );
  }
}
