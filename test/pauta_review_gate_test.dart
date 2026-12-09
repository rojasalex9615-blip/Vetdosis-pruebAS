import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_review_gate.dart';

ManufacturerPauta _pauta(String id, {required bool validated}) =>
    ManufacturerPauta.read({
      'id': id,
      'product_url': 'https://www.diccionarioveterinarioplm.com/x',
      'review_status': validated ? 'validado' : 'pendiente',
    });

void main() {
  test('la beta y el desarrollo muestran las pautas sin revisar', () {
    expect(mostrarPautasSinRevisar('beta'), isTrue);
    expect(mostrarPautasSinRevisar(''), isTrue);
  });

  test('la integración no las muestra', () {
    expect(mostrarPautasSinRevisar('integration'), isFalse);
    expect(mostrarPautasSinRevisar('integracion'), isFalse);
  });

  test('visiblesSinRevisar filtra según el canal', () {
    expect(visiblesSinRevisar([1, 2, 3], canal: 'beta'), hasLength(3));
    expect(visiblesSinRevisar([1, 2, 3], canal: 'integration'), isEmpty);
  });

  test('las validadas se muestran también en integración', () {
    final validated = _pauta('v', validated: true);
    final pending = _pauta('p', validated: false);

    expect(
      pautasVisibles([validated, pending], canal: 'integration').map((p) => p.id),
      ['v'],
    );
    expect(
      pautasVisibles([validated, pending], canal: 'beta').map((p) => p.id),
      ['v', 'p'],
    );
  });
}
