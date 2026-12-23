import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/domain/portal_continuation.dart';

void main() {
  test('Registration returns only to same-origin public continuation', () {
    final current = Uri.parse(
      'https://vetdosis-pro.pages.dev/app/?acceso=registro&token=fake#private',
    );
    final next = portalContinuationUri(
      current,
      PortalContinuation.registration,
    );
    expect(next.toString(), 'https://vetdosis-pro.pages.dev/bienvenida/registro/');
    expect(next!.query, isEmpty);
    expect(next.fragment, isEmpty);
  });

  test('English and interest stay on the same preview origin', () {
    final current = Uri.parse('https://preview.example.test:444/app/?lang=en');
    expect(
      portalContinuationUri(current, PortalContinuation.interest).toString(),
      'https://preview.example.test:444/en/welcome/interest/',
    );
  });

  test('Nonintegrated or non-HTTPS origins stay in the app', () {
    for (final url in [
      'https://example.test/',
      'https://example.test/other/',
      'http://example.test/app/',
      'https://user:pass@example.test/app/',
      'vetdosis://auth/app/',
    ]) {
      expect(
        portalContinuationUri(
          Uri.parse(url),
          PortalContinuation.registration,
        ),
        isNull,
      );
    }
  });
}
