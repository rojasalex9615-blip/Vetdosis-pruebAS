/// Only explicit user input, never generated messages or clinical history.
class PatientDraft {
  const PatientDraft({
    this.name = '',
    this.species = '',
    this.breed = '',
    this.sex = 'sin especificar',
  });
  final String name, species, breed, sex;

  static final _command = RegExp(
    r'^(?:registra(?:r)?|crea(?:r)?|agrega(?:r)?|da(?:r)? de alta|nuevo)\s+(?:(?:a|un|al)\s+)?(?:nuevo\s+)?paciente\b[\s:,]*',
    caseSensitive: false,
  );

  static final _formCommand = RegExp(
    r'^(?:abre|abrir)\s+(?:el\s+)?formulario\s+(?:de\s+)?(?:registro|alta)\s+(?:de\s+)?(?:un\s+)?paciente\s+nuevo\b(?:\s+llamad[oa])?[\s:,]*',
    caseSensitive: false,
  );
  static bool isCommand(String text) =>
      _command.hasMatch(text.trim()) || _formCommand.hasMatch(text.trim());

  /// Accept an explicit name and labeled fields, or name, species, sex.
  /// An ambiguous field stays out of the record until the user completes it.
  static PatientDraft parse(String text) {
    final parts = text
        .trim()
        .replaceFirst(_command, '')
        .replaceFirst(_formCommand, '')
        .split(RegExp(r'[,;\n]'));
    final values = <String, String>{};
    final label = RegExp(
      r'^(nombre|especie|raza|sexo)\s*[:=]\s*(.*)$',
      caseSensitive: false,
    );
    for (final (index, raw) in parts.indexed) {
      final part = raw.trim();
      if (part.isEmpty) continue;
      final match = label.firstMatch(part);
      final value = (match?.group(2) ?? part).trim();
      final sex = const {'hembra', 'macho'}.contains(value.toLowerCase());
      final key =
          match?.group(1)?.toLowerCase() ??
          (index == 0
              ? 'nombre'
              : sex
              ? 'sexo'
              : index == 1
              ? 'especie'
              : _formCommand.hasMatch(text.trim()) && index == 3
              ? 'raza'
              : '');
      if (key.isEmpty ||
          values.containsKey(key) ||
          value.isEmpty ||
          value.length > 120 ||
          (key == 'sexo' && !sex) ||
          !RegExp(
            r"^[\p{L}\p{M}][\p{L}\p{M} .’'-]*$",
            unicode: true,
          ).hasMatch(value) ||
          RegExp(
            r'^(?:tutor|peso|teléfono|edad|dueño|tel|correo|dirección|propietario)\b',
            caseSensitive: false,
          ).hasMatch(value)) {
        throw const FormatException(
          'Separa los datos con comas. Ejemplo: Luna, Canino, hembra, raza: Labrador. Completa el tutor y otros datos en el formulario.',
        );
      }
      values[key] = value;
    }
    return PatientDraft(
      name: values['nombre'] ?? '',
      species: values['especie'] ?? '',
      breed: values['raza'] ?? '',
      sex: values['sexo']?.toLowerCase() ?? 'sin especificar',
    );
  }
}
