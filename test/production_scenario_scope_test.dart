import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/production/domain/porcino_repository.dart';
import 'package:vetdosis_pro/modules/production/domain/porcino_reference.dart';
import 'package:vetdosis_pro/modules/production/domain/porcino_calculators.dart';
import 'package:vetdosis_pro/modules/production/domain/aquaculture_species.dart';
import 'package:vetdosis_pro/modules/production/presentation/aquaculture_panels.dart';
import 'package:vetdosis_pro/vet_ui/vet_components.dart';
import 'package:vetdosis_pro/modules/production/presentation/porcino_panels.dart';
import 'package:vetdosis_pro/modules/production/presentation/production_menu.dart';

class ScenarioRepository implements PorcinoRepository {
  final records = <String, List<PorcinoBandPlan>>{};
  final writes = <(String, Map<String, dynamic>, String)>[];
  @override
  Future<List<PorcinoBandPlan>> listBandPlans(String clinicId) async =>
      List.of(records[clinicId] ?? []);
  @override
  Future<String> saveBandPlan(
    String clinicId,
    Map<String, dynamic> data, {
    required String operation,
  }) async {
    writes.add((clinicId, Map.of(data), operation));
    final id = 'plan-${writes.length}';
    (records[clinicId] ??= []).add(
      PorcinoBandPlan(
        id: id,
        name: data['nombre'] as String,
        species: 'cerdo',
        inputs: Map.from(data['entradas'] as Map),
        results: Map.from(data['resultados'] as Map? ?? {}),
        version: 1,
        updatedAt: DateTime.utc(2026),
      ),
    );
    return id;
  }

  @override
  Future<List<Map<String, dynamic>>> biosecurityRefs() async => [];
  @override
  Future<List<Map<String, dynamic>>> uppPhases() async => [];
  @override
  Future<List<Map<String, dynamic>>> uppWarnings() async => [];
  @override
  Future<bool> deleteBandPlan(
    String clinicId,
    String id, {
    required String operation,
  }) async => throw UnimplementedError();
}

Widget host(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);
Future<void> tap(WidgetTester t, String label) async {
  final target = find.text(label);
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> fill(WidgetTester t, String label, String value) async {
  final field = find.widgetWithText(TextField, label);
  await t.ensureVisible(field);
  await t.pumpAndSettle();
  await t.enterText(field, value);
}

void main() {
  for (final kind in ['personal', 'clinic']) {
    for (final width in [320.0, 360.0, 390.0]) {
      testWidgets(
        'investment saves $kind workspace from the directory at ${width.toInt()}dp',
        (t) async {
          await t.binding.setSurfaceSize(Size(width, 1000));
          addTearDown(() => t.binding.setSurfaceSize(null));
          final repo = ScenarioRepository();
          final member = ClinicMembership(
            clinicId: 'workspace-$kind',
            clinicName: 'Synthetic',
            userId: 'actor',
            role: ClinicRole.admin,
            workspaceKind: kind,
          );
          await t.pumpWidget(
            host(
              ProductionMenu(
                onNavigate: (_) {},
                member: member,
                porcino: repo,
                initialSpecies: 'Porcinos',
              ),
            ),
          );
          await t.pumpAndSettle();
          await tap(t, 'Planeación financiera');
          await tap(t, 'Inversión y costos');
          await fill(t, 'Concepto', 'Synthetic equipment');
          await fill(t, 'Precios cotizados por unidad (MXN)', '100');
          await tap(t, 'Agregar concepto');
          expect(find.text('Guardar escenario calculado'), findsOneWidget);
          await tap(t, 'Guardar escenario calculado');
          await fill(t, 'Nombre del escenario', 'Synthetic $kind plan');
          await tap(t, 'Guardar');
          expect(repo.writes, hasLength(1));
          expect(repo.writes.single.$1, member.clinicId);
          expect(repo.writes.single.$3, matches(RegExp(r'^[a-f0-9]{48}$')));
          expect(
            (repo.writes.single.$2['entradas'] as Map)['tipo'],
            'escenario_calculado',
          );
          await tap(t, 'Historial de escenarios');
          expect(find.text('Synthetic $kind plan'), findsOneWidget);
          Navigator.of(t.element(find.byType(SimpleDialog))).pop();
          await t.pumpAndSettle();
          await t.pageBack();
          await t.pumpAndSettle();
          await tap(t, 'Inversión y costos');
          expect(find.text('Guardar escenario calculado'), findsNothing);
          await tap(t, 'Historial de escenarios');
          await tap(t, 'Synthetic $kind plan');
          expect(find.textContaining('Synthetic equipment'), findsOneWidget);
          expect(find.text('Actualizar con cálculo actual'), findsNothing);
          expect(repo.writes, hasLength(1));
          expect(t.takeException(), isNull);
        },
      );
    }
  }
  testWidgets('silo history separates activity and can restore its inputs', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(800, 1800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final repo = ScenarioRepository();
    PorcinoBandPlan record(String name, String title) => PorcinoBandPlan(
      id: name,
      name: name,
      species: 'cerdo',
      inputs: {
        'herramienta': 'Silo',
        'title': title,
        'phase': 0,
        'animals': '27',
        'days': '4',
        'consumption': '2.4',
      },
      results: {},
      version: 1,
      updatedAt: null,
    );
    repo.records['workspace'] = [
      record('Gestation saved', 'Silo para gestación'),
      record('Growing saved', 'Silo para engorda'),
    ];
    await t.pumpWidget(
      host(
        PorcinoSiloPanel(
          title: 'Silo para gestación',
          phases: porcinoGestationFeed,
          repository: repo,
          clinicId: 'workspace',
        ),
      ),
    );

    await tap(t, 'Historial de escenarios');
    expect(find.text('Gestation saved'), findsOneWidget);
    expect(find.text('Growing saved'), findsNothing);
    await tap(t, 'Gestation saved');
    await tap(t, 'Recuperar entradas');
    expect(
      t
          .widget<TextField>(find.widgetWithText(TextField, 'Animales'))
          .controller!
          .text,
      '27',
    );
    expect(
      t
          .widget<TextField>(
            find.widgetWithText(TextField, 'Días de inventario deseado'),
          )
          .controller!
          .text,
      '4',
    );
    expect(
      t
          .widget<TextField>(
            find.widgetWithText(TextField, 'Consumo diario (kg/cabeza/día)'),
          )
          .controller!
          .text,
      '2.4',
    );
    expect(repo.writes, isEmpty);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'ventilation history separates stage and restores the selected variant',
    (t) async {
      await t.binding.setSurfaceSize(const Size(390, 1000));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final repo = ScenarioRepository();
      PorcinoBandPlan record(String name, String stage) => PorcinoBandPlan(
        id: name,
        name: name,
        species: 'cerdo',
        inputs: {
          'herramienta': 'Ventilación',
          'stage': stage,
          'animals': '31',
          'climate': 'cold',
          'table': 'imperial',
        },
        results: {},
        version: 1,
        updatedAt: null,
      );
      repo.records['workspace'] = [
        record('Gestation ventilation', 'Gestación'),
        record('Nursery ventilation', 'Destete'),
      ];
      await t.pumpWidget(
        host(
          PorcinoVentilationPanel(
            repository: repo,
            clinicId: 'workspace',
            stages: ventilationStages
                .where((s) => s.name == 'Gestación')
                .toList(),
          ),
        ),
      );

      await tap(t, 'Historial de escenarios');
      expect(find.text('Nursery ventilation'), findsNothing);
      await tap(t, 'Gestation ventilation');
      await tap(t, 'Recuperar entradas');
      expect(
        t
            .widget<TextField>(
              find.widgetWithText(TextField, 'Animales en la sala'),
            )
            .controller!
            .text,
        '31',
      );
      expect(
        t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Frío')).selected,
        isTrue,
      );
      expect(repo.writes, isEmpty);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('silo rejects a saved phase outside the available reference', (
    t,
  ) async {
    final repo = ScenarioRepository();
    repo.records['workspace'] = [
      const PorcinoBandPlan(
        id: 'bad',
        name: 'Invalid phase',
        species: 'cerdo',
        inputs: {
          'herramienta': 'Silo',
          'title': 'Silo para gestación',
          'phase': 999,
          'animals': '99',
          'days': '4',
          'consumption': '2.4',
        },
        results: {},
        version: 1,
        updatedAt: null,
      ),
    ];
    await t.pumpWidget(
      host(
        PorcinoSiloPanel(
          title: 'Silo para gestación',
          phases: porcinoGestationFeed,
          repository: repo,
          clinicId: 'workspace',
        ),
      ),
    );
    await fill(t, 'Animales', '10');
    await fill(t, 'Días de inventario deseado', '2');
    await tap(t, 'Calcular silo');
    await tap(t, 'Historial de escenarios');
    await tap(t, 'Invalid phase');
    await tap(t, 'Recuperar entradas');
    expect(
      find.text('La fase guardada no corresponde a esta actividad.'),
      findsOneWidget,
    );
    expect(
      t
          .widget<TextField>(find.widgetWithText(TextField, 'Animales'))
          .controller!
          .text,
      '10',
    );
    expect(repo.writes, isEmpty);
  });
  testWidgets('missing workspace does not invent a save target', (t) async {
    await t.pumpWidget(
      host(
        PorcinoSiloPanel(
          title: 'Silo para gestación',
          phases: porcinoGestationFeed,
        ),
      ),
    );
    await fill(t, 'Animales', '10');
    await fill(t, 'Días de inventario deseado', '2');
    await tap(t, 'Calcular silo');
    expect(find.text('Guardar escenario calculado'), findsNothing);
    expect(
      find.textContaining('El guardado no está disponible en este contexto'),
      findsOneWidget,
    );
  });
  testWidgets('space history restores only a compatible weight and floor', (
    t,
  ) async {
    final repo = ScenarioRepository();
    repo.records['workspace'] = [
      const PorcinoBandPlan(
        id: 'space',
        name: 'Nursery space',
        species: 'cerdo',
        inputs: {
          'herramienta': 'Espacio',
          'title': 'Espacio en destete',
          'weight': 30,
          'floor': 'solid',
          'animals': '42',
        },
        results: {},
        version: 1,
        updatedAt: null,
      ),
      const PorcinoBandPlan(
        id: 'other',
        name: 'Growing space',
        species: 'cerdo',
        inputs: {
          'herramienta': 'Espacio',
          'title': 'Espacio en engorda',
          'weight': 100,
          'floor': 'solid',
          'animals': '99',
        },
        results: {},
        version: 1,
        updatedAt: null,
      ),
    ];
    await t.pumpWidget(
      host(
        PorcinoSpacePanel(
          title: 'Espacio en destete',
          weights: porcinoNurseryWeights,
          icon: Icons.grid_on,
          repository: repo,
          clinicId: 'workspace',
        ),
      ),
    );

    await tap(t, 'Historial de escenarios');
    expect(find.text('Growing space'), findsNothing);
    await tap(t, 'Nursery space');
    await tap(t, 'Recuperar entradas');
    expect(
      t
          .widget<TextField>(
            find.widgetWithText(TextField, 'Animales en el corral o sala'),
          )
          .controller!
          .text,
      '42',
    );
    expect(
      t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '30 kg')).selected,
      isTrue,
    );
    expect(
      t
          .widget<ChoiceChip>(
            find.widgetWithText(ChoiceChip, 'Piso sólido (k=0.047)'),
          )
          .selected,
      isTrue,
    );
    expect(repo.writes, isEmpty);
  });
  test(
    'factory preserves seven groups, 34 porcine entries and ten aquaculture tools',
    () {
      expect(productionSpecies, hasLength(7));
      final repo = ScenarioRepository();
      const counts = {
        'Reproducción y gestación': 10,
        'Maternidad y destete': 6,
        'Crecimiento y engorda': 11,
        'Bioseguridad y ambiente': 6,
        'Planeación financiera': 1,
      };
      final stages = <String>{};
      for (final entry in counts.entries) {
        final panels = porcinoPanelsFor(
          entry.key,
          showCosts: true,
          repository: repo,
          clinicId: 'workspace',
        );
        expect(
          panels.where((p) => p is! SizedBox && p is! VetNotice),
          hasLength(entry.value),
        );
        stages.addAll(
          panels.whereType<PorcinoVentilationPanel>().expand(
            (p) => p.stages.map((s) => s.name),
          ),
        );
      }
      expect(stages, hasLength(5));
      for (final species in FishSpecies.values) {
        expect(
          aquaculturePanelsFor(
            species,
          ).where((p) => p is! SizedBox && p is! AquacultureSpeciesPanel),
          hasLength(10),
        );
      }
    },
  );
}
