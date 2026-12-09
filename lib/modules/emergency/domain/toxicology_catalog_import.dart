import 'dart:convert';
import 'toxicology_catalog.dart';

ToxicologyCatalog importToxicologyCatalog(Iterable<String> documents) {
  final variants = <ToxicologyVariant>[];
  String requiredText(Object? value) {
    if (value is! String || value.trim().isEmpty) {
      throw const FormatException('Missing reference field');
    }
    return value;
  }

  for (final document in documents) {
    final root = jsonDecode(document);
    if (root is! Map<String, dynamic> ||
        root['schema'] != 1 ||
        root['publicationStatus'] != 'staging' ||
        root['variants'] is! List) {
      throw const FormatException('Unsupported toxicology document');
    }
    for (final row in root['variants'] as List) {
      if (row is! Map<String, dynamic> ||
          row['automaticRecommendation'] != false) {
        throw const FormatException('Invalid toxicology variant');
      }
      final details = <String, String>{};
      for (final key in [
        'exposure', 'mechanism', 'signs', 'onset', 'diagnosis',
        'treatmentSummary', 'reviewNotes'
      ]) {
        final value = row[key];
        if (value == null) continue;
        if (value is List && key == 'signs') {
          details[key] = value.map(requiredText).join('\n');
        } else {
          details[key] = requiredText(value);
        }
      }
      final aliases = row['aliases'] ?? [];
      if (aliases is! List) {
        throw const FormatException('Invalid aliases');
      }
      variants.add(ToxicologyVariant(
        id: requiredText(row['id']),
        agent: requiredText(row['agent']),
        species: requiredText(row['species']),
        source: requiredText(row['source'] ?? root['source']),
        locator: requiredText(row['pages'] ?? row['locator']),
        sourceContrast: requiredText(row['sourceContrast']),
        clinicalReview: requiredText(row['clinicalReview']),
        context: row['context'] == null ? null : requiredText(row['context']),
        details: details,
        aliases: aliases.map(requiredText).toList(),
      ));
    }
  }
  return ToxicologyCatalog(variants);
}
