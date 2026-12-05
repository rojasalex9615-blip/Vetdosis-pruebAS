import 'package:vetdosis_pro/modules/doses/presentation/commercial_package_dose_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/section_menu.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';

void main() {
  testWidgets('Calculation menu separates dose and clinical tools', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final repository = SettingsRepository();
    final model = CoreViewModel(repository, await repository.load());
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: model,
              builder: (context, _) => model.screen == 'Inicio'
                  ? CalculationMenu(onNavigate: model.navigate)
                  : Text(model.screen),
            ),
          ),
        ),
      ),
    );
    expect(find.text('Dosis por principio activo'), findsOneWidget);
    expect(find.text('Cálculos de dosis rápidos'), findsOneWidget);
    expect(find.text('Cálculos de dosis especializados'), findsOneWidget);
    expect(find.text('Consulta bibliográfica rápida'), findsOneWidget);
    expect(find.text('Paciente y dosis indicada'), findsNothing);
    await tester.tap(find.text('Dosis por principio activo'));
    await tester.pumpAndSettle();
    expect(model.screen, 'Dosis por principio activo');
    model.navigate('Inicio');
    await tester.pumpAndSettle();
    expect(find.text('Dosis por marca comercial'), findsOneWidget);
    await tester.tap(find.text('Dosis por marca comercial'));
    await tester.pumpAndSettle();
    expect(find.byType(CommercialPackageDoseScreen), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Operaciones de dosis'), findsOneWidget);
    expect(find.text('Cálculos clínicos'), findsOneWidget);
    await tester.ensureVisible(find.text('Operaciones de dosis'));
    await tester.tap(find.text('Operaciones de dosis'));
    await tester.pumpAndSettle();
    expect(find.text('Operaciones de dosis'), findsOneWidget);
  });
}
