import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_math_tools.dart';

void main() {
  for (final count in ['3.0', '3,0', '3.5']) {
    testWidgets('individual count $count is checked as an exact integer', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(700, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DoseMathTools(initialMode: DoseMathMode.perAnimal),
            ),
          ),
        ),
      );
      await tester.enterText(find.byKey(const ValueKey('dosePerAnimal')), '2');
      await tester.enterText(find.byKey(const ValueKey('animalCount')), count);
      await tester.ensureVisible(find.text('Calcular'));
      await tester.tap(find.text('Calcular'));
      await tester.pumpAndSettle();
      if (count == '3.5') {
        expect(
          find.text('El número de individuos debe ser entero.'),
          findsOneWidget,
        );
        expect(find.text('7 mg'), findsNothing);
      } else {
        expect(find.text('6 mg'), findsOneWidget);
        expect(
          find.text('El número de individuos debe ser entero.'),
          findsNothing,
        );
      }
    });
  }
}
