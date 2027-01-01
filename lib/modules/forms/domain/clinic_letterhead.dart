/// The shared branding contract accepts a printable header of up to 2000
/// characters. Keep the contact block readable in older clients and exports.
class ClinicLetterhead {
  static const heading = 'Datos del establecimiento';
  static const labels = [
    'Dirección',
    'Teléfono / WhatsApp',
    'Correo de la clínica',
    'Registro del establecimiento',
    'MVZ a cargo de la clínica',
    'Cédula del MVZ a cargo',
  ];

  final Map<String, String> details = {};
  String notes;
  ClinicLetterhead(this.notes) {
    final lines = notes.split('\n');
    if (lines.first != heading) return;
    var i = 1;
    for (; i < lines.length && lines[i].isNotEmpty; i++) {
      final label = labels
          .where((key) => lines[i].startsWith('$key: '))
          .firstOrNull;
      if (label == null || details.containsKey(label)) {
        details.clear();
        return;
      }
      details[label] = lines[i].substring(label.length + 2);
    }
    if (details.isNotEmpty) notes = lines.skip(i + 1).join('\n');
  }

  String get header {
    final rows = [
      for (final label in labels)
        if ((details[label] ?? '').trim().isNotEmpty)
          '$label: ${details[label]!.trim()}',
    ];
    if (rows.isEmpty) return notes;
    return [
      heading,
      ...rows,
      if (notes.isNotEmpty) ...['', notes],
    ].join('\n');
  }

  String? get error {
    if (header.runes.length > 2000) {
      return 'Acorta el membrete completo a 2000 caracteres.';
    }
    if ((details[labels.last] ?? '').trim().isNotEmpty &&
        (details[labels[4]] ?? '').trim().isEmpty) {
      return 'Indica el nombre del MVZ al que pertenece la cédula.';
    }
    return null;
  }
}
