import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/presentation/commercial_package_dose_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/pauta_dose_calculator_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/vademecum_views.dart';

ManufacturerPauta _pauta(Map<String, dynamic> extra) => ManufacturerPauta.read({
  'id': 'p1',
  'product_name': 'PRODUCTO FIJO',
  'presentation': 'Frasco 100 mL',
  'species': 'Caninos',
  'ingredients': 'Fenbendazol',
  'literal': '1 mL por animal.',
  'warnings': <String>[],
  ...extra,
});

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.binding.setSurfaceSize(const Size(800, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(home: child));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('la pauta fija usa su cantidad y el número de individuos', (
    tester,
  ) async {
    await _pump(
      tester,
      PautaDoseCalculatorScreen(
        pauta: _pauta({
          'dose_amount': '1',
          'dose_unit': 'mL',
          'dose_reference': 'por animal',
          'rule': 'fija por animal',
        }),
      ),
    );

    expect(
      find.text('Esquema detectado: dosis fija por individuo'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).first, '3');
    await tester.ensureVisible(find.text('Calcular esta pauta'));
    await tester.tap(find.text('Calcular esta pauta'));
    await tester.pumpAndSettle();

    expect(find.text('3 mL'), findsOneWidget);
    expect(
      find.text('1 mL por individuo × 3 individuo(s). El peso no interviene.'),
      findsOneWidget,
    );
  });

  testWidgets('la pauta por bandas usa la banda del peso ingresado', (
    tester,
  ) async {
    await _pump(
      tester,
      PautaDoseCalculatorScreen(
        pauta: _pauta({
          'dose_amount': '1 a 5',
          'dose_unit': 'mL',
          'dose_reference': 'por animal',
          'rule': 'bandas de peso',
          'weight_bands': '2-10 kg: 1 ml; 10-20 kg: 2 ml; >20 kg: 5 ml',
          'literal':
              'Caninos: 2 a 10 kg: 1 ml. 10 a 20 kg: 2 ml. Más de 20 kg: 5 ml.',
        }),
      ),
    );

    expect(find.text('Esquema detectado: bandas de peso'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '15');
    await tester.ensureVisible(find.text('Calcular esta pauta'));
    await tester.tap(find.text('Calcular esta pauta'));
    await tester.pumpAndSettle();

    expect(find.text('2 mL'), findsOneWidget);
    expect(find.textContaining('15 kg'), findsOneWidget);
  });

  testWidgets('la pauta en agua usa los litros preparados', (tester) async {
    await _pump(
      tester,
      PautaDoseCalculatorScreen(
        pauta: _pauta({
          'dose_amount': '2 a 10',
          'dose_unit': 'g',
          'dose_reference': 'por litro de agua de bebida',
          'rule': 'agua/alimento',
          'literal': '2 a 10 g por litro de agua de bebida.',
        }),
      ),
    );

    expect(find.text('Esquema detectado: agua o alimento'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '100');
    await tester.ensureVisible(find.text('Calcular esta pauta'));
    await tester.tap(find.text('Calcular esta pauta'));
    await tester.pumpAndSettle();

    expect(find.text('200 a 1000 g'), findsOneWidget);
  });

  testWidgets('solo abre pauta específica con permiso y unidad de empaque', (tester) async {
    final pauta = _pauta({
      'dose_amount': '1',
      'dose_unit': 'mL',
      'dose_reference': 'por 10 kg de peso',
      'rule': 'proporcional al peso',
      'literal': '1 mL por 10 kg de peso',
    });
    final agente = _pauta({
      'id': 'agente',
      'dose_amount': '5',
      'dose_unit': 'mg',
      'dose_reference': 'por kg de peso',
      'rule': 'proporcional al peso',
    });
    expect(pauta.canCalculate, isTrue);
    expect(pauta.calculator, PautaCalculator.package);
    await _pump(tester, PautaListScreen(
      title: 'PERMISOS',
      pautas: [pauta, agente],
      canCalculate: false,
    ));
    expect(find.textContaining('Calcular pauta específica'), findsNothing);
    await tester.pumpWidget(MaterialApp(home: PautaListScreen(
      title: 'PERMISOS',
      pautas: [pauta, agente],
      canCalculate: true,
    )));
    await tester.pumpAndSettle();
    final button = find.text('Calcular pauta específica · Caninos');
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(CommercialPackageDoseScreen), findsOneWidget);
    expect(find.text('Dato en revisión, no usar en pacientes'), findsOneWidget);
  });

  testWidgets('el canal de integración no abre la pauta ni por ruta directa', (
    tester,
  ) async {
    final fija = _pauta({
      'dose_amount': '1',
      'dose_unit': 'mL',
      'dose_reference': 'por animal',
      'rule': 'fija por animal',
    });
    await _pump(
      tester,
      PautaDoseCalculatorScreen(pauta: fija, canal: 'integration'),
    );

    expect(find.text('Pauta no disponible en este canal.'), findsOneWidget);
    expect(find.text('Calcular esta pauta'), findsNothing);
  });

  testWidgets('beta abre la revisión de un esquema fijo', (tester) async {
    final fija = _pauta({
      'dose_amount': '1',
      'dose_unit': 'mL',
      'dose_reference': 'por animal',
      'rule': 'fija por animal',
    });
    await _pump(
      tester,
      PautaListScreen(
        title: 'BETA',
        pautas: [fija],
        canCalculate: true,
        canal: 'beta',
      ),
    );

    final button = find.text('Calcular pauta específica · Caninos');
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(
      find.text('Esquema detectado: dosis fija por individuo'),
      findsOneWidget,
    );
  });

  testWidgets('desarrollo no amplía a esquemas no proporcionales', (
    tester,
  ) async {
    final fija = _pauta({
      'dose_amount': '1',
      'dose_unit': 'mL',
      'dose_reference': 'por animal',
      'rule': 'fija por animal',
    });
    await _pump(
      tester,
      PautaListScreen(
        title: 'DEV',
        pautas: [fija],
        canCalculate: true,
        canal: '',
      ),
    );

    expect(find.textContaining('Calcular pauta específica'), findsNothing);
  });

  testWidgets('beta no abre una pauta con avisos de integridad', (
    tester,
  ) async {
    final dudosa = _pauta({
      'dose_amount': '1',
      'dose_unit': 'mL',
      'dose_reference': 'por animal',
      'rule': 'fija por animal',
      'warnings': ['referencia ambigua'],
    });
    await _pump(
      tester,
      PautaListScreen(
        title: 'BETA',
        pautas: [dudosa],
        canCalculate: true,
        canal: 'beta',
      ),
    );

    expect(find.textContaining('Calcular pauta específica'), findsNothing);
  });
}
