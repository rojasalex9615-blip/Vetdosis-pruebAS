import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/production/domain/farm_registry.dart';
import 'package:vetdosis_pro/modules/production/domain/production_farm.dart';
import 'package:vetdosis_pro/modules/production/presentation/production_dashboard.dart';
import 'package:vetdosis_pro/modules/production/presentation/production_menu.dart';

class _Registry implements ProductionFarmRepository, FarmRegistry {
  final rows = <(String, String, String), List<RegisteredFarm>>{};
  @override
  Future<List<RegisteredFarm>> farms(
    String clinic,
    String user,
    String species,
  ) async => rows[(clinic, user, species)] ?? [];

  @override
  Future<String> createFarm(
    String clinic,
    String species,
    Map<String, String> data,
    String operation,
  ) async {
    expect(operation, hasLength(48));
    rows[(clinic, 'a', species)] = [RegisteredFarm('north', data['name']!)];
    return 'north';
  }

  @override
  Future<void> assignBatch(String clinic, String batch, String farm) async =>
      throw UnimplementedError();

  @override
  Future<FarmSnapshot> load(
    String clinicId, {
    required List<String> especies,
  }) async => FarmSnapshot(
    batches: [
      for (final name in ['north', 'south'])
        FarmBatch(
          id: name,
          codigo: name,
          nombre: 'Lote $name',
          especie: 'bovino',
          proposito: 'leche',
          estado: 'activo',
          cabezas: 5,
          fechaInicio: DateTime(2026),
          farmId: name,
        ),
    ],
  );
}

Future<void> tap(WidgetTester t, String label) async {
  final finder = find.text(label);
  await t.ensureVisible(finder);
  await t.pumpAndSettle();
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Peces solo pide la especie cuando la herramienta la utiliza', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProductionMenu(initialSpecies: 'Peces', onNavigate: (_) {}),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, 'Recambio de agua');
    expect(find.byType(SimpleDialog), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    await tap(t, 'Siembra y biomasa');
    expect(find.byType(SimpleDialog), findsOneWidget);
    await t.tap(
      find.descendant(
        of: find.byType(SimpleDialog),
        matching: find.text('Trucha'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(SimpleDialog), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(
      t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Trucha')).selected,
      isTrue,
    );
  });

  testWidgets('Alta y filtro por veterinario, espacio y especie', (t) async {
    final repo = _Registry();
    final selections = <(String, String, String), String>{};
    Future<void> show(String user, String clinic, String species) async {
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ProductionDashboard(
                onNavigate: (_) {},
                selectedFarms: selections,
                member: ClinicMembership(
                  clinicId: clinic,
                  clinicName: clinic,
                  userId: user,
                  role: ClinicRole.mvz,
                  workspaceKind: clinic == 'p' ? 'personal' : 'clinic',
                ),
                farm: repo,
                initialSpecies: species,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    await show('a', 'c', 'Bovinos');
    await tap(t, 'Nueva granja');
    await t.enterText(find.byType(TextFormField).first, 'Rancho Norte');
    await tap(t, 'Guardar');
    expect(find.text('Rancho Norte'), findsOneWidget);
    expect(find.text('Lote north'), findsOneWidget);
    expect(find.text('Lote south'), findsNothing);
    for (final (user, clinic, species) in [
      ('b', 'c', 'Bovinos'),
      ('a', 'p', 'Bovinos'),
      ('a', 'c', 'Porcinos'),
    ]) {
      await show(user, clinic, species);
      expect(find.text('Rancho Norte'), findsNothing);
    }
    await show('a', 'c', 'Bovinos');
    expect(find.text('Rancho Norte'), findsOneWidget);
    expect(find.text('Lote south'), findsNothing);
  });

  testWidgets('El panel abre calculadoras por especie sin exigir actividad', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ProductionMenu(
              initialViewDashboard: true,
              onNavigate: (_) {},
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, 'Porcinos');
    await tap(t, 'Calculadoras de Porcinos');
    expect(find.text('Crecimiento y conversión del lote'), findsOneWidget);
    expect(find.text('Flujo de bandas'), findsOneWidget);
    expect(find.text('Abrir herramientas de incubación'), findsNothing);
    await tap(t, 'Volver a especies');
    await tap(t, 'Aves');
    expect(find.text('Abrir herramientas de incubación'), findsOneWidget);
    expect(find.text('Capacidad e instalaciones avícolas'), findsOneWidget);
    expect(find.text('Flujo de bandas'), findsNothing);
  });
}
