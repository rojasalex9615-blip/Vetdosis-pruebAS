import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/commercial_package_dose.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_catalog.dart';
import 'package:vetdosis_pro/modules/doses/domain/quantity.dart';
import 'package:vetdosis_pro/modules/doses/presentation/commercial_package_dose_screen.dart';

CommercialPackageDose fictionalPackage({
  String amount = '1',
  String perKg = '10',
  CommercialPackageUnit unit = CommercialPackageUnit.tablet,
}) => CommercialPackageDose(
  productName: 'Producto ficticio',
  presentation: 'Tableta de prueba ficticia',
  labelInstruction: '1 tableta por 10 kg (ejemplo aritmético no clínico)',
  quantityOnLabel: Quantity.parse(amount),
  forWeightKg: Quantity.parse(perKg),
  unit: unit,
);

void main() {
  test('25 kg at 1 tablet per 10 kg yields 2 tablets and a half', () {
    final r = fictionalPackage().calculate(
      Quantity.parse('25'),
      tabletPartsAllowed: 2,
    );
    expect(r.amount.display(), '2,5');
    expect(r.quantityText, '2 tabletas + 1/2 de tableta');
    expect(r.tablets!.exactlyDivisible, true);
    expect(r.tablets!.fractionWarning, isNull);
  });

  test('quarter and three-quarter tablets are represented exactly', () {
    expect(
      fictionalPackage()
          .calculate(Quantity.parse('12.5'), tabletPartsAllowed: 4)
          .quantityText,
      '1 tableta + 1/4 de tableta',
    );
    expect(
      fictionalPackage()
          .calculate(Quantity.parse('7.5'), tabletPartsAllowed: 4)
          .quantityText,
      '3/4 de tableta',
    );
    expect(
      fictionalPackage()
          .calculate(Quantity.parse('5'), tabletPartsAllowed: 4)
          .quantityText,
      '1/2 de tableta',
    );
  });

  test('do not propose half tablet unless package explicitly allows it', () {
    final noSplit = fictionalPackage().calculate(Quantity.parse('25'));
    expect(noSplit.tabletFractionRepresentable, false);
    expect(noSplit.tablets!.fractionWarning, contains('No redondear'));
    expect(noSplit.quantityText, contains('2,5'));

    final onlyHalves = fictionalPackage().calculate(
      Quantity.parse('12.5'),
      tabletPartsAllowed: 2,
    );
    expect(onlyHalves.tabletFractionRepresentable, false);
  });

  test('no rounding to represent an unavailable fraction', () {
    final result = fictionalPackage().calculate(
      Quantity.parse('10'),
      tabletPartsAllowed: 4,
    );
    expect(result.tabletFractionRepresentable, true);
    final repeating = fictionalPackage(
      perKg: '3',
    ).calculate(Quantity.parse('1'), tabletPartsAllowed: 4);
    expect(repeating.tabletFractionRepresentable, false);
    expect(repeating.tablets!.fractionWarning, isNotNull);
  });

  test('non-tablet units never get a tablet breakdown', () {
    final r = fictionalPackage(
      unit: CommercialPackageUnit.ml,
    ).calculate(Quantity.parse('25'));
    expect(r.quantityText, '2,5 mL');
    expect(r.tablets, isNull);
  });

  test('missing product label and nonpositive parameters do not calculate', () {
    expect(
      () => fictionalPackage().calculate(Quantity.parse('0')),
      throwsFormatException,
    );
    expect(
      () => fictionalPackage(amount: '0').calculate(Quantity.parse('10')),
      throwsFormatException,
    );
    expect(
      () => fictionalPackage().calculate(
        Quantity.parse('10'),
        tabletPartsAllowed: 3,
      ),
      throwsFormatException,
    );
    final blank = CommercialPackageDose(
      productName: ' ',
      presentation: 'test',
      labelInstruction: 'test',
      quantityOnLabel: Quantity.parse('1'),
      forWeightKg: Quantity.parse('10'),
      unit: CommercialPackageUnit.tablet,
    );
    expect(() => blank.calculate(Quantity.parse('10')), throwsFormatException);
  });

  testWidgets(
    'La entrada manual se identifica como cálculo de dosis avanzado',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: CommercialPackageDoseScreen()),
      );
      expect(find.text('Cálculo de dosis avanzado'), findsOneWidget);
      expect(find.text('Datos de la pauta'), findsOneWidget);
      expect(
        find.textContaining(
          'Cálculo manual: sin dosis precargada del Vademécum.',
        ),
        findsOneWidget,
      );
      // Sin pauta precargada no hay aviso de dato en revisión.
      expect(find.text(unvalidatedPautaNotice), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('una pauta del fabricante avisa en pantalla y en el resultado', (
    tester,
  ) async {
    // El asset se lee fuera de la zona de tiempo falso del test; dentro de
    // ella la carga se queda esperando y agota el tiempo.
    final catalog = await tester.runAsync(ManufacturerPautaCatalog.load);
    final pauta = catalog!.pautas.firstWhere(
      (p) => p.canCalculate && p.calculator == PautaCalculator.package,
    );
    await tester.pumpWidget(
      MaterialApp(home: CommercialPackageDoseScreen(initialPauta: pauta)),
    );
    await tester.pumpAndSettle();

    // Aviso fijo en la pantalla, antes de calcular.
    expect(find.text(unvalidatedPautaNotice), findsOneWidget);

    // El profesional confirma y calcula con un peso.
    final product = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == 'Nombre comercial',
    );
    await tester.scrollUntilVisible(
      product,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(product, 'RESPIFLOX');

    final weight = find.byWidgetPredicate(
      (w) =>
          w is TextField && w.decoration?.labelText == 'Peso del animal (kg)',
    );
    await tester.scrollUntilVisible(
      weight,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(weight, '20');

    final confirm = find.text('La pauta del empaque es proporcional al peso');
    await tester.scrollUntilVisible(
      confirm,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    final button = find.text('Calcular cantidad según empaque');
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(button);
    await tester.pumpAndSettle();

    // El resultado existe y vuelve a llevar el aviso, sin confundirse con
    // un resultado aprobado.
    expect(find.text('Cantidad aritmética del producto'), findsOneWidget);
    expect(find.text(unvalidatedPautaNotice), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });

  testWidgets('inline product search and OCR keep dose fields unconfirmed', (
    tester,
  ) async {
    const first = ManufacturerProduct(
      name: 'Marca ficticia Alfa',
      manufacturer: 'Laboratorio A',
      ingredients: 'Agente ficticio',
      form: 'Tableta',
      sourceUrl: 'https://www.diccionarioveterinarioplm.com/test-a',
      researchStatus: 'Pendiente',
      notes: 'Fixture',
      reportName: 'Fixture',
      reportText: 'Fixture',
      reportUrl: 'https://example.com/a',
    );
    const second = ManufacturerProduct(
      name: 'Marca ficticia Alfa',
      manufacturer: 'Laboratorio B',
      ingredients: 'Agente ficticio',
      form: 'Suspensión',
      sourceUrl: 'https://www.diccionarioveterinarioplm.com/test-b',
      researchStatus: 'Pendiente',
      notes: 'Fixture',
      reportName: 'Fixture',
      reportText: 'Fixture',
      reportUrl: 'https://example.com/b',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CommercialPackageDoseScreen(
          catalog: ManufacturerCatalog([first, second], '', ''),
          pautas: ManufacturerPautaCatalog([], ''),
          labelReader: (_) async => 'Marca ficticia Alfa 99 mL por 1 kg',
        ),
      ),
    );
    final search = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          w.decoration?.labelText ==
              'Buscar producto, fabricante o ingrediente',
    );
    await tester.scrollUntilVisible(
      search,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(search, 'Alfa');
    await tester.pumpAndSettle();
    expect(find.text('Laboratorio A · Tableta'), findsOneWidget);
    expect(find.text('Laboratorio B · Suspensión'), findsOneWidget);
    expect(find.text('Cálculo de dosis avanzado'), findsOneWidget);

    final scan = find.byTooltip('Escanear etiqueta');
    await tester.ensureVisible(scan);
    await tester.tap(scan);
    // The camera/gallery sheet opens over an indeterminate scan indicator.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final cameraChoice = find.text('Tomar foto de etiqueta');
    expect(cameraChoice, findsOneWidget);
    await tester.tap(cameraChoice);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Texto reconocido (sin verificar)'),
      findsOneWidget,
    );
    final match = find.text('Laboratorio B · Suspensión');
    await tester.ensureVisible(match);
    await tester.tap(match);
    await tester.pumpAndSettle();

    final amount = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          w.decoration?.labelText == 'Cantidad indicada en el empaque',
    );
    await tester.scrollUntilVisible(
      amount,
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.widget<TextField>(amount).controller!.text, isEmpty);
    expect(find.text('Cálculo de dosis avanzado'), findsOneWidget);
    final confirm = find.widgetWithText(
      CheckboxListTile,
      'La pauta del empaque es proporcional al peso',
    );
    expect(tester.widget<CheckboxListTile>(confirm).value, isFalse);
    expect(tester.takeException(), isNull);
  });
}
