import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/presentation/rapid_documented_dose_screen.dart';

void main() {
  testWidgets('rapid dose explains a species search without a documented pauta', (
    tester,
  ) async {
    final catalog = FarmacologicoCatalog.parse(
      File('assets/clinical/farmacologico.v1.json').readAsStringSync(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [RapidDocumentedDoseScreen(catalog: catalog, embedded: true)],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Especie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Caballo').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Ivermectina');
    await tester.pump();
    expect(
      find.text('No hay pautas documentadas para esta búsqueda y especie.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('copy includes the arithmetic result and documentary source', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String copied = '';
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    final catalog = FarmacologicoCatalog.parse(
      File('assets/clinical/farmacologico.v1.json').readAsStringSync(),
    );
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: RapidDocumentedDoseScreen(catalog: catalog))),
    );
    await tester.tap(find.text('Especie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Perro').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Amoxicilina');
    await tester.pump();
    await tester.tap(find.text('Amoxicilina').last);
    await tester.pump();
    await tester.tap(find.byType(RadioListTile<String>).first);
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, 'Peso en kg'), '5');
    await tester.pump();
    await tester.ensureVisible(find.text('Copiar cálculo'));
    await tester.tap(find.text('Copiar cálculo'));
    await tester.pump();
    expect(copied, contains('Peso: 5 kg'));
    expect(copied, contains('Fuente:'));
    expect(copied, contains('Resultado aritmético:'));
    expect(copied, contains('requiere revisión clínica'));
  });
}
