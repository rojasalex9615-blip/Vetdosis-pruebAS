class ToxicologyVariant {
  ToxicologyVariant({
    required this.id,
    required this.agent,
    required this.species,
    required this.source,
    required this.locator,
    required this.sourceContrast,
    required this.clinicalReview,
    this.context,
    Map<String, String> details = const {},
    List<String> aliases = const [],
  }) : details = Map.unmodifiable(details),
       aliases = List.unmodifiable(aliases) {
    if ([id, agent, species, source, locator, sourceContrast, clinicalReview]
        .any((value) => value.trim().isEmpty)) {
      throw ArgumentError('Incomplete toxicology provenance');
    }
  }

  final String id, agent, species, source, locator;
  final String sourceContrast, clinicalReview;
  final String? context;
  final Map<String, String> details;
  final List<String> aliases;

  bool get automaticRecommendation => false;
}

String _normalize(String value) {
  var result = value.trim().toLowerCase();
  const accents = {'á':'a','é':'e','í':'i','ó':'o','ú':'u','ü':'u'};
  for (final entry in accents.entries) {
    result = result.replaceAll(entry.key, entry.value);
  }
  return result;
}

String _speciesKey(String value) {
  final normalized = _normalize(value);
  // Explicit common-name equivalents only. Never expand taxonomic groups
  // or conflate distinct species (e.g. mouse/rat or horse/donkey).
  const aliases = {
    'perro': 'canino', 'perra': 'canino', 'perros': 'canino',
    'perras': 'canino', 'canina': 'canino', 'caninos': 'canino',
    'caninas': 'canino',
    'gato': 'felino', 'gata': 'felino', 'gatos': 'felino',
    'gatas': 'felino', 'felina': 'felino', 'felinos': 'felino',
    'felinas': 'felino',
    'vaca': 'bovino', 'toro': 'bovino', 'bovina': 'bovino',
    'vacas': 'bovino', 'toros': 'bovino', 'bovinos': 'bovino',
    'bovinas': 'bovino', 'novillo': 'bovino', 'becerro': 'bovino',
    'coneja': 'conejo', 'conejos': 'conejo', 'conejas': 'conejo',
    'oveja': 'ovino', 'ovejas': 'ovino', 'borrego': 'ovino',
    'borregos': 'ovino', 'cordero': 'ovino', 'carnero': 'ovino',
    'ovina': 'ovino', 'ovinos': 'ovino', 'ovinas': 'ovino',
    'cabra': 'caprino', 'cabras': 'caprino', 'chivo': 'caprino',
    'cabrito': 'caprino', 'caprina': 'caprino', 'caprinos': 'caprino',
    'caprinas': 'caprino',
    'caballo': 'equino', 'caballos': 'equino', 'yegua': 'equino',
    'yeguas': 'equino', 'potro': 'equino', 'potrillo': 'equino',
    'equina': 'equino', 'equinos': 'equino', 'equinas': 'equino',
    'cerdo': 'porcino', 'cerda': 'porcino', 'cerdos': 'porcino',
    'cerdas': 'porcino', 'lechon': 'porcino', 'puerco': 'porcino',
    'porcina': 'porcino', 'porcinos': 'porcino', 'porcinas': 'porcino',
    'ratas': 'rata', 'ratones': 'raton',
    'burro': 'asno', 'burra': 'asno', 'burros': 'asno',
    'asnos': 'asno', 'mulas': 'mula',
    'aves': 'ave', 'roedores': 'roedor',
  };
  return aliases[normalized] ?? normalized;
}

class ToxicologyCatalog {
  ToxicologyCatalog(Iterable<ToxicologyVariant> entries)
      : entries = List.unmodifiable(entries) {
    if (this.entries.map((e) => e.id).toSet().length != this.entries.length) {
      throw ArgumentError('Duplicate toxicology variant ID');
    }
  }

  final List<ToxicologyVariant> entries;

  List<ToxicologyVariant> search({
    required String species,
    String query = '',
  }) {
    final target = _speciesKey(species);
    if (target.isEmpty) return const [];
    final term = _normalize(query);
    return List.unmodifiable(entries.where((entry) =>
      _speciesKey(entry.species) == target &&
      [entry.agent, ...entry.aliases].any((name) =>
        _normalize(name).contains(term))));
  }
}
