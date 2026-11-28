import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/dose_math_seed.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_input_review_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_math_tools.dart';

void main() {
  test(
    'printed units can be suggested, but body weight is never inferred from packaging',
    () {
      final seed = suggestDoseMathInputs(
        'PRUEBA 2 mg/kg, 20 mg/2 mL. Envase para 10 kg.',
      );
      expect(seed.weight, isEmpty);
      expect(seed.dose, '2');
      expect(seed.concentration, '10');
    },
  );
  test(
    'ranges, multiple values, percentages, grouping ambiguity and nonterminating ratios remain blank',
    () {
      for (final label in [
        '5–10 mg/kg',
        '5 a 10 mg/kg',
        '1,000 mg/kg',
        '-5 mg/kg',
      ]) {
        expect(suggestDoseMathInputs(label).dose, isEmpty, reason: label);
      }
      for (final label in [
        '2%',
        '1 mg/mL + 2 mg/mL',
        '1 mg/3 mL',
        '5–10 mg/mL',
      ]) {
        expect(
          suggestDoseMathInputs(label).concentration,
          isEmpty,
          reason: label,
        );
      }
    },
  );
  test('only an explicit patient-weight label can suggest body weight', () {
    expect(suggestDoseMathInputs('Peso del paciente: 12,5 kg').weight, '12.5');
    expect(suggestDoseMathInputs('Peso neto 10 kg').weight, isEmpty);
    expect(
      suggestDoseMathInputs('Concentración 10, 5 mg/mL').concentration,
      isEmpty,
    );
  });
  testWidgets('review requires explicit confirmation and any edit resets it', (
    t,
  ) async {
    DoseMathSeed? returned;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                returned = await Navigator.push<DoseMathSeed>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const DoseInputReviewScreen(
                      seed: DoseMathSeed(
                        concentration: '20',
                        sourceText: 'Fuente sintética: 20 mg/mL',
                      ),
                    ),
                  ),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Abrir'));
    await t.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Usar datos confirmados');
    await t.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(t.widget<FilledButton>(button).onPressed, isNull);
    await t.tap(find.byType(CheckboxListTile));
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(button).onPressed, isNotNull);
    final dose = find.widgetWithText(TextField, 'Dosis indicada (mg/kg)');
    await t.scrollUntilVisible(
      dose,
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.enterText(dose, '2');
    await t.pumpAndSettle();
    await t.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(t.widget<FilledButton>(button).onPressed, isNull);
    await t.tap(find.byType(CheckboxListTile));
    await t.pump();
    await t.tap(button);
    await t.pumpAndSettle();
    expect(returned!.dose, '2');
    expect(returned!.concentration, '20');
    expect(returned!.sourceText, contains('Fuente sintética'));
  });
  testWidgets(
    'imported inputs are not calculated automatically and changed fields require reconfirmation',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DoseMathTools(
                initialInputs: DoseMathSeed(
                  weight: '5',
                  dose: '2',
                  concentration: '20',
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('0,5 mL'), findsNothing);
      final button = find.widgetWithText(FilledButton, 'Calcular');
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.text('0,5 mL'), findsOneWidget);
      final dose = find.byKey(const ValueKey('dose'));
      await t.ensureVisible(dose);
      await t.enterText(dose, '3');
      await t.pumpAndSettle();
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.text('0,75 mL'), findsNothing);
      expect(
        find.textContaining('Confirma los datos actuales'),
        findsOneWidget,
      );
      await t.ensureVisible(find.byType(CheckboxListTile));
      await t.tap(find.byType(CheckboxListTile));
      await t.pump();
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.text('0,75 mL'), findsOneWidget);
    },
  );
  testWidgets(
    'recorded weight is revalidated before arithmetic and failure clears results',
    (t) async {
      var valid = true;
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
                validateInputs: () async => valid,
              ),
            ),
          ),
        ),
      );
      final button = find.widgetWithText(FilledButton, 'Calcular');
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.text('0,5 mL'), findsOneWidget);
      valid = false;
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.text('0,5 mL'), findsNothing);
      expect(find.textContaining('ya no están vigentes'), findsOneWidget);
      expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('weight')))
            .controller!
            .text,
        isEmpty,
      );
    },
  );
}
