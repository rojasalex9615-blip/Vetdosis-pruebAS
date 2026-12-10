import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_catalog.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_dose_plan.dart';
import 'package:vetdosis_pro/modules/doses/presentation/manufacturer_catalog_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/manufacturer_pauta_section.dart';
import 'package:vetdosis_pro/modules/doses/presentation/commercial_package_dose_screen.dart';

ManufacturerPauta _pauta(Map<String, dynamic> extra) => ManufacturerPauta.read({
  'id': 'p1',
  'product_name': 'PRODUCTO FIJO',
  'manufacturer': 'Laboratorio',
  'product_url': 'https://example.test/p1',
  'presentation': 'Frasco 100 mL',
  'species': 'Caninos',
  'ingredients': 'Fenbendazol',
  'literal': '1 mL por 10 kg de peso.',
  'warnings': <String>[],
  ...extra,
});

ManufacturerPauta _packagePauta() => _pauta({
  'dose_amount': '1',
  'dose_unit': 'mL',
  'dose_reference': 'por 10 kg de peso',
  'rule': 'proporcional al peso',
  'literal': '1 mL por 10 kg de peso.',
});

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.binding.setSurfaceSize(const Size(900, 3000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(home: child));
  await tester.pumpAndSettle();
}

void main() {
  test('el revisor en beta abre mg/kg sin ampliar el canal de integración', () {
    final agente = _pauta({
      'dose_amount': '5',
      'dose_unit': 'mg',
      'dose_reference': 'por kg de peso',
      'rule': 'proporcional al peso',
      'literal': '5 mg por kg de peso.',
    });
    expect(agente.calculator, PautaCalculator.agent);
    expect(
      puedeAbrirPautaParaRevision(agente, canCalculate: true, canal: 'beta'),
      isTrue,
    );
    // Un canal sin revisión explícita conserva solo las pautas de empaque.
    expect(
      puedeAbrirPautaParaRevision(agente, canCalculate: true, canal: 'dev'),
      isFalse,
    );
    expect(
      puedeAbrirPautaParaRevision(
        agente,
        canCalculate: true,
        canal: 'integration',
      ),
      isFalse,
    );
  });

  testWidgets('la ficha abre su calculadora cuando la política lo permite', (
    tester,
  ) async {
    final opened = <ManufacturerPauta>[];
    await _pump(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: ManufacturerPautaSection(
            pautas: [_packagePauta()],
            onCalculate: opened.add,
            canOpenPauta: (p) =>
                puedeAbrirPautaParaRevision(p, canCalculate: true, canal: 'beta'),
          ),
        ),
      ),
    );

    final button = find.text('Calcular esta pauta');
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(opened.single.id, 'p1');
  });

  testWidgets('la ficha no calcula con avisos de integridad ni sin permiso', (
    tester,
  ) async {
    final dudosa = _pauta({
      'dose_amount': '1',
      'dose_unit': 'mL',
      'dose_reference': 'por 10 kg de peso',
      'rule': 'proporcional al peso',
      'literal': '1 mL por 10 kg de peso.',
      'warnings': ['referencia ambigua'],
    });
    await _pump(
      tester,
      Scaffold(
        body: ManufacturerPautaSection(
          pautas: [dudosa],
          onCalculate: (_) {},
          canOpenPauta: (p) =>
              puedeAbrirPautaParaRevision(p, canCalculate: true, canal: 'beta'),
        ),
      ),
    );
    expect(find.text('Calcular esta pauta'), findsNothing);

    await _pump(
      tester,
      Scaffold(
        body: ManufacturerPautaSection(
          pautas: [_packagePauta()],
          onCalculate: (_) {},
          canOpenPauta: (p) => puedeAbrirPautaParaRevision(
            p,
            canCalculate: false,
            canal: 'beta',
          ),
        ),
      ),
    );
    expect(find.text('Calcular esta pauta'), findsNothing);
  });

  testWidgets('el catálogo abre la pauta específica desde la ficha', (
    tester,
  ) async {
    const product = ManufacturerProduct(
      name: 'PRODUCTO FIJO',
      manufacturer: 'Laboratorio',
      ingredients: 'Fenbendazol',
      form: 'Frasco',
      sourceUrl: 'https://example.test/p1',
      researchStatus: 'verificado',
      notes: '',
      reportName: 'Informe',
      reportText: 'Texto del informe',
      reportUrl: 'https://drive.google.com/informe',
    );
    final catalog = ManufacturerCatalog(
      [product],
      'Historial',
      'https://drive.google.com/historial',
    );
    final pautas = ManufacturerPautaCatalog([_packagePauta()], 'Nota');

    await _pump(
      tester,
      ManufacturerCatalogScreen(
        catalog: catalog,
        pautas: pautas,
        canCalculate: true,
      ),
    );

    await tester.enterText(find.byType(TextField), 'PRODUCTO FIJO');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'PRODUCTO FIJO'));
    await tester.pumpAndSettle();

    final button = find.text('Calcular esta pauta');
    await tester.scrollUntilVisible(
      button,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(button, findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.byType(CommercialPackageDoseScreen), findsOneWidget);
    expect(find.text('Dato en revisión, no usar en pacientes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sin permiso de cálculo la ficha del catálogo es solo lectura', (
    tester,
  ) async {
    const product = ManufacturerProduct(
      name: 'PRODUCTO FIJO',
      manufacturer: 'Laboratorio',
      ingredients: 'Fenbendazol',
      form: 'Frasco',
      sourceUrl: 'https://example.test/p1',
      researchStatus: 'verificado',
      notes: '',
      reportName: 'Informe',
      reportText: 'Texto del informe',
      reportUrl: 'https://drive.google.com/informe',
    );
    final catalog = ManufacturerCatalog(
      [product],
      'Historial',
      'https://drive.google.com/historial',
    );
    final pautas = ManufacturerPautaCatalog([_packagePauta()], 'Nota');

    await _pump(
      tester,
      ManufacturerCatalogScreen(catalog: catalog, pautas: pautas),
    );

    await tester.enterText(find.byType(TextField), 'PRODUCTO FIJO');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'PRODUCTO FIJO'));
    await tester.pumpAndSettle();

    expect(find.text('Calcular esta pauta'), findsNothing);
    expect(find.text('Calcular según el empaque'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
