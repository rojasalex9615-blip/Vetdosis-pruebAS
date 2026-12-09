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
    final catalog = await loadToxicologyCatalog(includeGlmStaging: false);
    expect(catalog.entries.map((e) => e.id),
      importToxicologyCatalog([documented]).entries.map((e) => e.id));
  });

  test('GLM staging is opt-in and preserves all original variants', () async {
    final uam = File('docs/toxicologia-fichas-uam2021.json').readAsStringSync();
    final glm = File('docs/toxicologia-glm52.json').readAsStringSync();
    final asset = File('assets/clinical/toxicologia-glm52.json').readAsStringSync();
    final original = jsonDecode(glm) as Map<String, dynamic>;
    final staged = jsonDecode(asset) as Map<String, dynamic>;
    expect(staged.containsKey('speciesNormalization'), isFalse);
    expect(staged['variants'], original['variants']);
    final existing = await loadToxicologyCatalog(includeGlmStaging: false);
    final combined = await loadToxicologyCatalog(includeGlmStaging: true);
    expect(existing.entries.length, 14);
    expect(combined.entries.length, 25);
    expect(combined.entries.map((e) => e.id),
      importToxicologyCatalog([uam, glm]).entries.map((e) => e.id));
    expect(combined.entries.every((e) =>
      e.clinicalReview == 'pending' && !e.automaticRecommendation), isTrue);
    expect(existing.entries.any((e) => e.id.startsWith('glm52-')), isFalse);
    expect(combined.search(species: 'Caballo', query: 'Senecio')
      .map((e) => e.id), ['glm52-senecio-equino']);
    expect(combined.search(species: 'Oveja', query: 'Senecio')
      .map((e) => e.id), ['glm52-senecio-ovino']);
    expect(combined.search(species: 'Cabra', query: 'Nitratos')
      .map((e) => e.id), ['glm52-nitrate-caprino']);
    expect(combined.search(species: 'Ratón'), isEmpty);
    expect(combined.search(species: 'Burro'), isEmpty);
    expect(combined.search(species: 'Mula'), isEmpty);
    expect(combined.search(species: 'Rata').map((e) => e.id),
      ['uam2021-ptaquilosido-rata']);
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

  test('taxonomic groups and distinct species never expand matches', () {
    final catalog = importToxicologyCatalog([document([
      variant('rat', 'rata'), variant('mouse', 'raton'),
      variant('bird', 'ave'), variant('chicken', 'gallina'),
      variant('rodent', 'roedor'), variant('hamster', 'hamster'),
      variant('horse', 'equino'), variant('donkey', 'asno'),
    ])]);
    expect(catalog.search(species: 'Ratón').map((e) => e.id), ['mouse']);
    expect(catalog.search(species: 'Rata').map((e) => e.id), ['rat']);
    expect(catalog.search(species: 'Gallina').map((e) => e.id), ['chicken']);
    expect(catalog.search(species: 'Ave').map((e) => e.id), ['bird']);
    expect(catalog.search(species: 'Hámster').map((e) => e.id), ['hamster']);
    expect(catalog.search(species: 'Roedor').map((e) => e.id), ['rodent']);
    expect(catalog.search(species: 'Burro').map((e) => e.id), ['donkey']);
    expect(catalog.search(species: 'Caballo').map((e) => e.id), ['horse']);
    expect(catalog.search(species: 'Mula'), isEmpty);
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
}
