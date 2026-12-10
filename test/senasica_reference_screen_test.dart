import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/presentation/senasica_reference_screen.dart';

void main() {
  test('SENASICA is limited to the explicit test channels', () {
    expect(showSenasicaReference('beta'), isTrue);
    expect(showSenasicaReference('integration'), isTrue);
    expect(showSenasicaReference('production'), isFalse);
    expect(showSenasicaReference(''), isFalse);
  });

  testWidgets('A registered brand without dose opens a consult-only record', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: SenasicaReferenceScreen()));
    await tester.runAsync(() async {
      for (var attempt = 0; attempt < 100; attempt++) {
        if (find
            .byKey(const ValueKey('senasica-search'))
            .evaluate()
            .isNotEmpty) {
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    final search = find.byKey(const ValueKey('senasica-search'));
    await tester.enterText(search, 'Q-0024-027');
    await tester.pumpAndSettle();
    expect(find.text('TELMIVET'), findsOneWidget);
    await tester.tap(find.text('TELMIVET'));
    await tester.pumpAndSettle();
    expect(
      find.text('Ficha de referencia · Sin pauta en este padrón'),
      findsOneWidget,
    );
    expect(find.text('Calcular'), findsNothing);
    expect(find.text('Asignar a paciente'), findsNothing);
  });
}
