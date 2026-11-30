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
    final target = _normalize(species);
    if (target.isEmpty) return const [];
    final term = _normalize(query);
    return List.unmodifiable(entries.where((entry) =>
      _normalize(entry.species) == target &&
      [entry.agent, ...entry.aliases].any((name) =>
        _normalize(name).contains(term))));
  }
}
