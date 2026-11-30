import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import '../lib/modules/emergency/domain/toxicology_catalog_import.dart';

void main() {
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
}
