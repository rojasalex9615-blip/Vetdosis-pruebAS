import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/dose_math_seed.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_input_review_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_math_tools.dart';

void main() {
  testWidgets('an edit during review validation cannot pass as confirmed', (
    t,
  ) async {
    t.view.physicalSize = const Size(700, 1200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final validation = Completer<bool>();
    await t.pumpWidget(
      MaterialApp(
        home: DoseInputReviewScreen(
          seed: const DoseMathSeed(
            weight: '5',
            dose: '2',
            concentration: '20',
            recordedWeight: true,
          ),
          validate: () => validation.future,
        ),
      ),
    );
    await t.tap(find.byType(CheckboxListTile));
    await t.pump();
    await t.tap(find.text('Usar datos confirmados'));
    await t.pump();
    await t.enterText(
      find.widgetWithText(TextField, 'Dosis indicada (mg/kg)'),
      '3',
    );
    await t.pump();
    validation.complete(true);
    await t.pumpAndSettle();
    expect(find.byType(DoseInputReviewScreen), findsOneWidget);
    expect(find.textContaining('Los datos cambiaron'), findsOneWidget);
    expect(
      t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      false,
    );
  });
  testWidgets(
    'a change while revalidating weight requires a new confirmation before arithmetic',
    (t) async {
      t.view.physicalSize = const Size(700, 1200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final validation = Completer<bool>();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DoseMathTools(
                initialInputs: const DoseMathSeed(
                  weight: '5',
                  dose: '2',
                  concentration: '20',
                  recordedWeight: true,
                ),
                validateInputs: () => validation.future,
              ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Calcular'));
      await t.pump();
      await t.enterText(find.byKey(const ValueKey('dose')), '3');
      await t.pump();
      validation.complete(true);
      await t.pumpAndSettle();
      expect(find.text('0,75 mL'), findsNothing);
      expect(find.textContaining('Los datos cambiaron'), findsOneWidget);
      expect(
        t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        false,
      );
    },
  );
}
