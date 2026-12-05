import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
