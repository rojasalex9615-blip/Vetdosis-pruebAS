import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_math_menu.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_math_tools.dart';

void main() {
  testWidgets('specialized operations have independent screens', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DoseMathMenu())),
    );
    expect(find.byType(ListTile), findsNWidgets(DoseMathMode.values.length));
    await tester.ensureVisible(find.text('Regla de tres por peso'));
    await tester.tap(find.text('Regla de tres por peso'));
    await tester.pumpAndSettle();
    final tool = tester.widget<DoseMathTools>(find.byType(DoseMathTools));
    expect(tool.initialMode, DoseMathMode.ruleOfThree);
    expect(tool.showModeSelector, isFalse);
    expect(find.byType(DropdownButtonFormField<DoseMathMode>), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Conversión métrica'), findsOneWidget);
  });
}
