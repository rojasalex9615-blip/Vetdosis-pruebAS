import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_math_tools.dart';

void main() {
  testWidgets(
    'A fixed per-animal dose is independent of weight and requires whole individuals',
    (t) async {
      t.view.physicalSize = const Size(700, 1400);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: DoseMathTools())),
        ),
      );
      await t.tap(find.byType(DropdownButtonFormField<DoseMathMode>));
      await t.pumpAndSettle();
      await t.tap(find.text('Dosis fija por individuo').last);
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('weight')), findsNothing);
      await t.enterText(find.byKey(const ValueKey('dosePerAnimal')), '1.25');
      await t.enterText(find.byKey(const ValueKey('animalCount')), '1');
      await t.tap(find.text('Calcular'));
      await t.pumpAndSettle();
      expect(find.text('1,25 mg'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('animalCount')), '3');
      await t.tap(find.text('Calcular'));
      await t.pumpAndSettle();
      expect(find.text('3,75 mg'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('animalCount')), '1.5');
      await t.tap(find.text('Calcular'));
      await t.pumpAndSettle();
      expect(
        find.text('El número de individuos debe ser entero.'),
        findsOneWidget,
      );
      expect(find.text('3,75 mg'), findsNothing);
    },
  );
}
