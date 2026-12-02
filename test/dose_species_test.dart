import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/dose_species.dart';

void main() {
  test('La especie del fabricante se traduce a la especie Ramsey', () {
    expect(ramseySpeciesFor('Caninos'), 'Perro');
    expect(ramseySpeciesFor('Perro'), 'Perro');
    expect(ramseySpeciesFor('Felinos'), 'Gato');
    expect(ramseySpeciesFor('Bovinos'), 'Bovino');
    expect(ramseySpeciesFor('Equinos'), 'Equino');
    expect(ramseySpeciesFor('Conejos'), 'Conejo');
    expect(ramseySpeciesFor('Reptiles'), 'Reptil');
  });

  test('Una especie sin pauta Ramsey no hereda otra', () {
    expect(ramseySpeciesFor('Porcinos'), isNull);
    expect(ramseySpeciesFor('Aves'), isNull);
    expect(ramseySpeciesFor(''), isNull);
  });
}
