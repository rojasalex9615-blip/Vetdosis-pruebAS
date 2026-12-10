import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/presentation/commercial_package_dose_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/vademecum_views.dart';

ManufacturerPauta _packagePauta() => ManufacturerPauta.read({
  'id': 'p1',
  'product_name': 'PRODUCTO EMPAQUE',
  'manufacturer': 'Laboratorio',
  'product_url': 'https://example.test/p1',
  'presentation': 'Frasco 100 mL',
  'species': 'Caninos',
  'ingredients': 'Fenbendazol',
  'dose_amount': '1',
  'dose_unit': 'mL',
  'dose_reference': 'por 10 kg de peso',
  'rule': 'proporcional al peso',
  'literal': '1 mL por 10 kg de peso.',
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

    await _tap(
      tester,
      find.text('La pauta del empaque es proporcional al peso'),
    );
    await _tap(tester, find.text('Calcular cantidad según empaque'));

    expect(find.text('Cantidad aritmética del producto'), findsOneWidget);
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
        pautas: [_packagePauta()],
        canCalculate: true,
        canal: 'beta',
      ),
    );
    await _tap(tester, find.textContaining('Calcular pauta específica'));

    expect(find.byType(CommercialPackageDoseScreen), findsOneWidget);
    expect(find.text('Dato en revisión, no usar en pacientes'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
