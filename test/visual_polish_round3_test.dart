import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/exotics/presentation/exotics_menu.dart';
import 'package:vetdosis_pro/modules/exotics/presentation/allometric_calculator.dart';
import 'package:vetdosis_pro/modules/production/presentation/production_dashboard.dart';
import 'package:vetdosis_pro/vet_ui/vet_neu_choice_strip.dart';
import 'package:vetdosis_pro/vet_ui/vet_theme.dart';

Widget _wrap(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  testWidgets('Selector de una fila conserva texto, selección y desplazamiento', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var selected = 0;
    await tester.pumpWidget(_wrap(StatefulBuilder(
      builder: (context, setState) => VetNeuChoiceStrip<int>(
        options: const [
          (0, 'Catálogo y Especies', Icons.home, VetColors.brandSky),
          (1, 'Dashboard Pecuario', Icons.dashboard, VetColors.violet),
          (2, 'Reproducción', Icons.favorite, VetColors.pink),
          (3, 'Alimento', Icons.restaurant, VetColors.mint),
        ],
        selected: selected,
        onChanged: (value) => setState(() => selected = value),
      ),
    )));
    final last = find.widgetWithText(ChoiceChip, 'Alimento');
    await tester.ensureVisible(last);
    await tester.pumpAndSettle();
    await tester.tap(last);
    await tester.pumpAndSettle();
    expect(selected, 3);
    expect(tester.widget<ChoiceChip>(last).selected, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dosificación conserva los tres campos y la ecuación existente', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: MassMedicationModal(species: 'Bovinos'))));
    expect(find.text('Volumen de tinaco / bebedero (L)'), findsOneWidget);
    expect(find.text('Dosis meta en agua (mg/L o ppm)'), findsOneWidget);
    expect(find.text('Concentración del producto comercial (%)'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), '100');
    await tester.enterText(find.byType(TextField).at(1), '10');
    await tester.enterText(find.byType(TextField).at(2), '10');
    await tester.pumpAndSettle();
    expect(find.textContaining('Principio activo total: 1.0 g'), findsOneWidget);
    expect(find.textContaining('10.0 gramos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Dashboard enlaza una sola calculadora alométrica al panel canónico', (tester) async {
    await tester.pumpWidget(_wrap(const ExoticsMenu(initialViewDashboard: true)));
    await tester.pumpAndSettle();
    expect(find.byType(AllometricCalculatorCard), findsNothing);
    final open = find.text('Abrir calculadora');
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.byType(AllometricCalculatorCard), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
