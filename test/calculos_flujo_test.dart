import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/commercial_package_dose.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/presentation/commercial_package_dose_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/vademecum_views.dart';

ManufacturerPauta _pauta({
  String id = 'p1',
  String productName = 'PRODUCTO EMPAQUE',
  String ingredients = 'Fenbendazol',
  String presentation = 'Frasco 100 mL',
  String doseAmount = '1',
  String doseUnit = 'mL',
  String doseReference = 'por 10 kg de peso',
}) => ManufacturerPauta.read({
  'id': id,
  'product_name': productName,
  'manufacturer': 'Laboratorio',
  'product_url': 'https://example.test/$id',
  'presentation': presentation,
  'species': 'Caninos',
  'ingredients': ingredients,
  'dose_amount': doseAmount,
  'dose_unit': doseUnit,
  'dose_reference': doseReference,
  'rule': 'proporcional al peso',
  'literal': '$doseAmount $doseUnit por 10 kg de peso.',
  'warnings': <String>[],
});

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.binding.setSurfaceSize(const Size(900, 6000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(home: child));
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

String _text(WidgetTester tester, String label) =>
    tester.widget<TextField>(_field(label)).controller!.text;

CommercialPackageUnit _unit(WidgetTester tester) => tester
    .widget<DropdownButtonFormField<CommercialPackageUnit>>(
      find.byType(DropdownButtonFormField<CommercialPackageUnit>),
    )
    .initialValue!;

Future<void> _fill(WidgetTester tester, String label, String value) async {
  await tester.enterText(_field(label), value);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('la entrada manual ofrece nombre comercial y principio activo', (
    tester,
  ) async {
    await _pump(tester, const CommercialPackageDoseScreen());
    expect(_field('Nombre comercial'), findsOneWidget);
    expect(_field('Principio activo'), findsOneWidget);
    expect(find.textContaining('Cálculo manual'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la entrada manual exige al menos nombre o principio activo', (
    tester,
  ) async {
    await _pump(tester, const CommercialPackageDoseScreen());
    await _tap(tester, find.text('Calcular cantidad según empaque'));
    expect(
      find.text('Indica el nombre comercial o el principio activo de la pauta.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('con solo el principio activo la identidad manual es valida', (
    tester,
  ) async {
    await _pump(tester, const CommercialPackageDoseScreen());
    await _fill(tester, 'Principio activo', 'Fenbendazol');
    await _fill(tester, 'Presentación / concentración del empaque', 'Suspensión 100 mg/mL');
    await _fill(tester, 'Posología literal del empaque', '1 mL por 10 kg');
    await _fill(tester, 'Especie indicada', 'Caninos');
    await _fill(tester, 'Vía de administración indicada', 'Oral');
    await _fill(tester, 'Intervalo o frecuencia indicada', 'Cada 24 h');
    await _fill(tester, 'Peso del animal (kg)', '20');
    await _fill(tester, 'Cantidad indicada en el empaque', '1');
    await _fill(tester, 'Por cada cuántos kg', '10');
    await _tap(tester, find.text('Calcular cantidad según empaque'));
    expect(find.textContaining('Selecciona explícitamente la unidad'), findsOneWidget);
    await _tap(tester, find.byType(DropdownButtonFormField<CommercialPackageUnit>));
    await _tap(tester, find.text('mL').last);

    await _tap(
      tester,
      find.text('La pauta del empaque es proporcional al peso'),
    );
    await _tap(tester, find.text('Calcular cantidad según empaque'));

    expect(find.text('Cantidad aritmética del producto'), findsOneWidget);
    expect(find.text('2 mL'), findsOneWidget);
    await _fill(tester, 'Cantidad indicada en el empaque', '2');
    expect(find.text('Cantidad aritmética del producto'), findsNothing);
    expect(tester.widget<CheckboxListTile>(find.byType(CheckboxListTile).first).value, false);
    expect(
      find.text('Indica el nombre comercial o el principio activo de la pauta.'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('la pauta de empaque abre el formulario completo reutilizable', (
    tester,
  ) async {
    await _pump(
      tester,
      PautaListScreen(
        title: 'PRODUCTO EMPAQUE',
        pautas: [_pauta()],
        canCalculate: true,
        canal: 'beta',
      ),
    );
    await _tap(tester, find.textContaining('Calcular pauta específica'));

    final screen = tester.widget<CommercialPackageDoseScreen>(
      find.byType(CommercialPackageDoseScreen),
    );
    expect(screen.canal, 'beta');
    expect(find.text('Dato en revisión, no usar en pacientes'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('botón general conserva el canal de integración', (
    tester,
  ) async {
    await _pump(
      tester,
      PautaListScreen(
        title: 'PRODUCTO EMPAQUE',
        pautas: [_pauta()],
        canCalculate: true,
        canal: 'integration',
      ),
    );
    await _tap(tester, find.text('Calcular según el empaque'));
    expect(_text(tester, 'Cantidad indicada en el empaque'), '');
    expect(find.textContaining('Cálculo manual'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('precarga unidad mL, cantidad, referencia e identidad', (
    tester,
  ) async {
    await _pump(tester, CommercialPackageDoseScreen(initialPauta: _pauta()));
    expect(_text(tester, 'Nombre comercial'), 'PRODUCTO EMPAQUE');
    expect(_text(tester, 'Principio activo'), 'Fenbendazol');
    expect(_text(tester, 'Cantidad indicada en el empaque'), '1');
    expect(_text(tester, 'Por cada cuántos kg'), '10');
    expect(_unit(tester), CommercialPackageUnit.ml);
    expect(find.text('Dato en revisión, no usar en pacientes'), findsWidgets);
    expect(find.textContaining('no declara una unidad'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('precarga tableta(s) sin asumir mL', (tester) async {
    await _pump(
      tester,
      CommercialPackageDoseScreen(
        initialPauta: _pauta(
          id: 'p2',
          doseUnit: 'tableta',
          presentation: 'Caja 10 tabletas',
        ),
      ),
    );
    expect(_unit(tester), CommercialPackageUnit.tablet);
    expect(_text(tester, 'Cantidad indicada en el empaque'), '1');
    expect(_text(tester, 'Por cada cuántos kg'), '10');
    expect(_text(tester, 'Nombre comercial'), 'PRODUCTO EMPAQUE');
    expect(tester.takeException(), isNull);
  });

  testWidgets('unidad de empaque no reconocida: identidad sí, cantidad no', (
    tester,
  ) async {
    final pauta = _pauta(id: 'p3', doseUnit: 'bolos');
    expect(pauta.canCalculate, isTrue);
    expect(pauta.calculator, PautaCalculator.package);
    await _pump(tester, CommercialPackageDoseScreen(initialPauta: pauta));
    expect(_text(tester, 'Nombre comercial'), 'PRODUCTO EMPAQUE');
    expect(_text(tester, 'Cantidad indicada en el empaque'), '');
    expect(_text(tester, 'Por cada cuántos kg'), '');
    expect(find.textContaining('no declara una unidad'), findsOneWidget);
    expect(
      tester.widget<DropdownButtonFormField<CommercialPackageUnit>>(
        find.byType(DropdownButtonFormField<CommercialPackageUnit>),
      ).initialValue,
      isNull,
    );
    await _tap(tester, find.text('Calcular cantidad según empaque'));
    expect(
      find.text('Selecciona explícitamente la unidad del empaque antes de calcular.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('el canal de integración no precarga la pauta', (tester) async {
    await _pump(
      tester,
      CommercialPackageDoseScreen(initialPauta: _pauta(), canal: 'integration'),
    );
    expect(_text(tester, 'Cantidad indicada en el empaque'), '');
    expect(find.text('Dato en revisión, no usar en pacientes'), findsNothing);
    expect(find.textContaining('Cálculo manual'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el canal beta precarga la pauta', (tester) async {
    await _pump(
      tester,
      CommercialPackageDoseScreen(initialPauta: _pauta(), canal: 'beta'),
    );
    expect(_text(tester, 'Cantidad indicada en el empaque'), '1');
    expect(find.text('Dato en revisión, no usar en pacientes'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
