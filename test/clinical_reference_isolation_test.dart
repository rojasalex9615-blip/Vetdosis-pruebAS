import 'package:flutter_test/flutter_test.dart';
import '../lib/modules/forms/clinical/vitals_models.dart';
import '../lib/modules/forms/clinical/vital_reference_catalog.dart';
import '../lib/modules/doses/domain/quantity.dart';

void main() {
  test('exact aliases preserve exotic species', () {
    expect(speciesLabel('Canario'), 'Canario');
    expect(speciesLabel('Cerdo vietnamita'), 'Cerdo vietnamita');
    expect(speciesLabel('Ave rapaz'), 'Ave rapaz');
    expect(speciesLabel('Perra'), 'Canino');
    expect(speciesLabel('Gata'), 'Felino');
  });
  test('unverified reference is visible without a clinical band', () {
    final entry = VitalReferenceEntry(
      id: 'test', species: 'Canino', parameter: 'fc', unit: 'lpm',
      min: Quantity.parse('60'), max: Quantity.parse('180'),
      source: 'test fixture', reviewedAt: DateTime.utc(2026), verified: false,
    );
    final catalog = VitalReferenceCatalog(version: 'test', entries: [entry]);
    expect(catalog.readings(species: 'Canario', parameter: 'fc', rawValue: '100'), isEmpty);
    expect(catalog.readings(species: 'Perro', parameter: 'fc', rawValue: '100').single.band, isNull);
    expect(catalog.evaluate(species: 'Perro', parameter: 'fc', rawValue: '100'), isNull);
    expect(catalog.snapshotFor(species: 'Perro', values: {'fc': '100'}), isEmpty);
    expect(() => entry.band(Quantity.parse('100')), throwsFormatException);
  });
}
