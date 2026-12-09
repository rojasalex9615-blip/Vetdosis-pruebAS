import 'dart:convert';
import 'dart:io';
import 'package:vetdosis_pro/modules/emergency/data/toxicology_catalog_loader.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/domain/toxicology_catalog_import.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled catalog matches documented source and loads offline', () async {
    final documented = File('docs/toxicologia-fichas-uam2021.json').readAsStringSync();
    final bundled = File('assets/clinical/toxicologia-uam2021.json').readAsStringSync();
    expect(jsonDecode(bundled), jsonDecode(documented));
    final catalog = await loadToxicologyCatalog();
    expect(catalog.entries.map((e) => e.id),
      importToxicologyCatalog([documented]).entries.map((e) => e.id));
  });

  Map<String, dynamic> variant(String id, String species) => {
    'id': id, 'agent': 'Lantana', 'species': species, 'pages': '32',
    'aliases': ['Matizadilla'], 'signs': ['A', 'B'],
    'sourceContrast': 'original_checked_for_extracted_fields',
    'clinicalReview': 'pending', 'automaticRecommendation': false,
  };
  String document(List<Map<String, dynamic>> rows, {String source = 'Source A'}) =>
    jsonEncode({'schema': 1, 'publicationStatus': 'staging',
      'source': source, 'variants': rows});

  test('imports actual staged UAM document', () {
    final catalog = importToxicologyCatalog([
      File('docs/toxicologia-fichas-uam2021.json').readAsStringSync(),
    ]);
    expect(catalog.entries.length, greaterThanOrEqualTo(11));
    expect(catalog.entries.every((e) => !e.automaticRecommendation), isTrue);
  });

  test('keeps sources separate and filters exact species', () {
    final catalog = importToxicologyCatalog([
      document([variant('a', 'bovino'), variant('b', 'canino')]),
      document([variant('c', 'bovino')], source: 'Source B'),
    ]);
    final results = catalog.search(species: 'BOVINO', query: 'matizadilla');
    expect(results.map((e) => e.id), ['a', 'c']);
    expect(results.map((e) => e.source), ['Source A', 'Source B']);
    expect(catalog.search(species: 'felino'), isEmpty);
    expect(catalog.search(species: 'Vaca').map((e) => e.id), ['a', 'c']);
    expect(catalog.search(species: 'Perro').map((e) => e.id), ['b']);
    expect(catalog.search(species: 'rumiante'), isEmpty);
    expect(catalog.search(species: 'ovino'), isEmpty);
    expect(catalog.search(species: ''), isEmpty);
  });

  test('rejects duplicates, missing provenance and automatic advice', () {
    final row = variant('a', 'bovino');
    expect(() => importToxicologyCatalog([document([row, row])]),
      throwsArgumentError);
    expect(() => importToxicologyCatalog([document([
      {...row, 'pages': ''}
    ])]), throwsFormatException);
    expect(() => importToxicologyCatalog([document([
      {...row, 'automaticRecommendation': true}
    ])]), throwsFormatException);
  });
  test('GLM staging is opt-in and retains all source identities', () async {
    final glm = File('docs/toxicologia-glm52.json').readAsStringSync();
    final bundled = File('assets/clinical/toxicologia-glm52.json').readAsStringSync();
    final asset = jsonDecode(bundled) as Map<String, dynamic>;
    final original = jsonDecode(glm) as Map<String, dynamic>;
    expect(asset['variants'], original['variants']);
    expect(asset.containsKey('speciesNormalization'), isFalse);
    final staged = importToxicologyCatalog([glm]);
    expect(staged.entries.length, 11);
    expect(staged.entries.every((e) =>
      e.clinicalReview == 'pending' && !e.automaticRecommendation), isTrue);
    final normal = await loadToxicologyCatalog();
    final expanded = await loadToxicologyCatalog(includeStagedGlm: true);
    expect(normal.entries.any((e) => e.id.startsWith('glm52-')), isFalse);
    expect(expanded.entries.length, normal.entries.length + 11);
    expect(expanded.entries.map((e) => e.id).toSet().length, expanded.entries.length);
    expect(expanded.search(species: 'Cabra', query: 'Senecio')
        .map((e) => e.id), contains('glm52-senecio-caprino'));
    expect(expanded.search(species: 'Burro', query: 'Senecio'), isEmpty);
    expect(expanded.search(species: 'Ratón'), isEmpty);
  });

  test('normalizes exact synonyms without taxonomic broadening', () {
    final catalog = importToxicologyCatalog([document([
      for (final s in ['canino', 'felino', 'bovino', 'ovino', 'caprino',
        'equino', 'porcino', 'rata', 'ave', 'roedor', 'conejo'])
        variant(s, s),
    ])]);
    const positive = {
      ' PERROS ': 'canino', 'Gatas': 'felino', 'Vacas': 'bovino',
      'Borrego': 'ovino', 'Cabra': 'caprino', 'Yegua': 'equino',
      'Lechón': 'porcino', 'Ratas': 'rata', 'Conejas': 'conejo',
    };
    for (final entry in positive.entries) {
      expect(catalog.search(species: entry.key).single.id, entry.value);
    }
    for (final species in ['ratón', 'ratones', 'múrido', 'burro', 'asno',
      'mula', 'gallina', 'loro', 'canario', 'hámster', 'cobayo',
      'rumiante', 'oryctolagus', 'cuniculus', 'desconocido']) {
      expect(catalog.search(species: species), isEmpty, reason: species);
    }
  });
}
