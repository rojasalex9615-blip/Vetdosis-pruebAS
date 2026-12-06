import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/calculations/presentation/protocol_stages_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_math_menu.dart';

void main() {
  testWidgets('embedded operations remain visible in the app scroll view', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: ListView(children: const [DoseMathMenu(embedded: true)])),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Regla de tres por peso'), findsOneWidget);
  });

  testWidgets('protocol stages accept notes and review without a dose', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: ProtocolStagesScreen())),
      ),
    );
    expect(find.text('Premedicación'), findsOneWidget);
    expect(find.textContaining('No hay pautas clínicas precargadas'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Plan ficticio para revisión');
    await tester.pump();
    await tester.tap(find.text('Etapa revisada por el MVZ'));
    await tester.pump();
    expect(find.text('1 de 6 etapas revisadas'), findsOneWidget);
  });
}
