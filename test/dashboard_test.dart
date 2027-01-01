import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/operations/domain/operations_repository.dart';
import 'package:vetdosis_pro/modules/inventory/domain/inventory_repository.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_models.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/dashboard_view_model.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/dashboard_screen.dart';

class Agenda extends OperationsRepository {
  String? clinic;
  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async {
    this.clinic = clinic;
    return {'appointments': []};
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class BrokenStock implements InventoryRepository {
  int calls = 0;
  @override
  Future<dynamic> read(String command, Map<String, dynamic> args) async {
    calls++;
    throw StateError('offline');
  }

  @override
  Future<void> photo(String a, String b, int c, Uint8List d, String e) async {}
  @override
  Future<String> photoUrl(String path) async => '';
  @override
  Future<dynamic> write(String command, Map<String, dynamic> args) async =>
      null;
}

class TimezoneStock extends BrokenStock {
  @override
  Future<dynamic> read(String command, Map<String, dynamic> args) async =>
      {'timezone': 'America/Mexico_City'};
}

ClinicMembership member(ClinicRole role) => ClinicMembership(
  clinicId: 'clinic-A',
  clinicName: 'Clínica A',
  userId: 'user-A',
  role: role,
);
HospitalTask task(
  String id,
  String at, {
  HospitalTaskState state = HospitalTaskState.pending,
  String kind = 'medicacion',
  String? snooze,
}) => HospitalTask(
  id: id,
  stayId: 'stay',
  kind: kind,
  label: 'Tratamiento',
  instructions: '',
  dueAt: DateTime.parse(at),
  escalationMinutes: 15,
  state: state,
  version: 1,
  snoozedUntil: snooze == null ? null : DateTime.parse(snooze),
);
void main() {
  test('team panels respect server sections and old dashboard contracts', () {
    final adminModel = DashboardViewModel(member: member(ClinicRole.admin));
    adminModel.agenda = {
      'appointments': [],
      'tasks': [],
      'messages': [],
    };
    expect(adminModel.canShowTeamPanel('tasks'), isTrue);
    expect(adminModel.canShowTeamPanel('messages'), isTrue);
    adminModel.agenda = {
      'tasks': [],
      'messages': [],
      'sections': {'tasks': false, 'messages': true},
    };
    expect(adminModel.canShowTeamPanel('tasks'), isFalse);
    expect(adminModel.canShowTeamPanel('messages'), isTrue);
    adminModel.agenda = null;
    adminModel.errors['Agenda'] = 'No se pudo cargar';
    expect(adminModel.canShowTeamPanel('tasks'), isTrue);
    adminModel.dispose();

    final personal = DashboardViewModel(
      member: const ClinicMembership(
        clinicId: 'personal-space',
        clinicName: 'Espacio personal',
        userId: 'person',
        role: ClinicRole.estilista,
        workspaceKind: 'personal',
      ),
    );
    personal.agenda = {'tasks': [], 'messages': []};
    expect(personal.canShowTeamPanel('tasks'), isFalse);
    personal.dispose();
  });

  test(
    'Partial failure preserves agenda and never invents zero stock',
    () async {
      final agenda = Agenda();
      final stock = BrokenStock();
      final model = DashboardViewModel(
        member: member(ClinicRole.admin),
        operations: agenda,
        inventory: stock,
      );
      await model.load();
      expect(agenda.clinic, 'clinic-A');
      expect(model.agenda, isNotNull);
      expect(model.stock, isNull);
      expect(model.errors.keys, ['Inventario']);
      await model.load(offline: true);
      expect(model.agenda, isNull);
      expect(stock.calls, 1);
      model.dispose();
    },
  );
  test(
    'Inventory access is decided by the server, not the visual job',
    () async {
      final stock = BrokenStock();
      final model = DashboardViewModel(
        member: member(ClinicRole.estilista),
        inventory: stock,
      );
      await model.load();
      expect(stock.calls, 1);
      expect(model.stock, isNull);
      expect(model.errors, contains('Inventario'));
      model.dispose();
    },
  );
  test(
    'Agenda filters cancelled and completed future visits, sorts recent',
    () {
      final model = DashboardViewModel(
        member: member(ClinicRole.admin),
        now: () => DateTime.parse('2026-10-14T12:00:00Z'),
      );
      model.agenda = {
        'appointments': [
          {
            'patient_name': 'later',
            'starts_at': '2026-10-14T15:00:00Z',
            'state': 'agendado',
          },
          {
            'patient_name': 'cancelled',
            'starts_at': '2026-10-14T13:00:00Z',
            'state': 'cancelado',
          },
          {
            'patient_name': 'next',
            'starts_at': '2026-10-14T14:00:00Z',
            'state': 'agendado',
          },
          {
            'patient_name': 'yesterday',
            'starts_at': '2026-10-13T11:00:00Z',
            'state': 'entregado',
          },
          {
            'patient_name': 'today',
            'starts_at': '2026-10-14T11:00:00Z',
            'state': 'en_atencion',
          },
        ],
      };
      expect(model.upcoming.map((a) => a['patient_name']), ['next', 'later']);
      expect(model.recent.map((a) => a['patient_name']), [
        'today',
        'yesterday',
      ]);
      model.dispose();
    },
  );
  test(
    'Upcoming medication respects snooze, excludes completed and non-medication',
    () {
      final model = DashboardViewModel(
        member: member(ClinicRole.admin),
        now: () => DateTime.parse('2026-10-14T12:00:00Z'),
      );
      model.ward = HospitalSnapshot([], [
        task('due', '2026-10-14T11:00:00Z'),
        task('snoozed', '2026-10-14T11:00:00Z', snooze: '2026-10-14T13:00:00Z'),
        task('next', '2026-10-14T14:00:00Z'),
        task('done', '2026-10-14T11:00:00Z', state: HospitalTaskState.done),
        task('observation', '2026-10-14T11:00:00Z', kind: 'revision'),
      ]);
      expect(model.overdue.map((t) => t.id), ['due']);
      expect(model.nextDoses.map((t) => t.id), ['snoozed', 'next']);
      model.dispose();
    },
  );
  testWidgets('Inicio alinea la zona horaria con el selector de citas', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 1000);
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final model = DashboardViewModel(
      member: member(ClinicRole.admin),
      operations: Agenda(),
      inventory: TimezoneStock(),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DashboardScreen(
              model: model,
              homePilot: true,
              onNavigate: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final zone = find.text('Ciudad de México (CST)');
    final period = find.byTooltip('Periodo: Hoy');
    await tester.ensureVisible(period);
    expect(tester.getRect(zone).right, lessThan(tester.getRect(period).left));
    expect(tester.getCenter(zone).dy, closeTo(tester.getCenter(period).dy, 1));
    await tester.tap(period);
    await tester.pumpAndSettle();
    final week = find.widgetWithText(PopupMenuItem<int>, 'Semana');
    expect(week, findsOneWidget);
    await tester.tap(week);
    await tester.pumpAndSettle();
    final row = find.ancestor(of: zone, matching: find.byType(Row)).first;
    expect(
      find.descendant(of: row, matching: find.byTooltip('Periodo: Semana')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Inicio identifica solo la clínica activa', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Future<void> showClinic(String id, String name) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DashboardScreen(
                key: ValueKey(id),
                model: DashboardViewModel(
                  member: ClinicMembership(
                    clinicId: id,
                    clinicName: name,
                    userId: 'user-A',
                    role: ClinicRole.admin,
                  ),
                ),
                homePilot: true,
                onNavigate: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await showClinic('a', 'Clínica A');
    expect(find.text('Clínica activa: Clínica A'), findsOneWidget);
    await showClinic('b', 'Clínica B');
    expect(find.text('Clínica activa: Clínica A'), findsNothing);
    expect(find.text('Clínica activa: Clínica B'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Mobile dashboard, grouped calculations, settings and screen navigation',
    (tester) async {
      tester.view.physicalSize = const Size(390, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final repository = SettingsRepository();
      final model = CoreViewModel(repository, await repository.load());
      await tester.pumpWidget(VetDosisApp(model: model));
      await tester.pumpAndSettle();
      expect(find.text('Resumen de tu espacio'), findsNothing);
      expect(find.text('Inicio'), findsWidgets);
      expect(find.text('Resumen no disponible.'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Cálculos'),
        ),
        findsNothing,
      );
      expect(find.text('Planes'), findsNothing);
      expect(find.text('Estadísticas y respaldo'), findsNothing);
      tester.state<ScaffoldState>(find.byType(Scaffold).first).closeDrawer();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Cálculos'));
      await tester.pumpAndSettle();
      expect(find.text('Cálculos clínicos').last, findsOneWidget);
      await tester.ensureVisible(find.text('Cálculos clínicos').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cálculos clínicos').last);
      await tester.pumpAndSettle();
      expect(model.screen, 'Cálculos clínicos');
      // With no signed-in account, IA is not exposed in the AppBar.
      expect(find.byTooltip('Asistente IA'), findsNothing);
      model.navigate('Asistente IA');
      await tester.pumpAndSettle();
      expect(model.screen, 'Asistente IA');
      // Support and Settings are sections, not floating/AppBar actions.
      expect(find.byTooltip('Ayuda y soporte'), findsNothing);
      model.navigate('Ayuda y soporte');
      await tester.pumpAndSettle();
      expect(model.screen, 'Ayuda y soporte');
      expect(find.descendant(of: find.byType(AppBar), matching: find.byTooltip('Ajustes')), findsNothing);
      expect(find.widgetWithText(NavigationDestination, 'Ajustes'), findsOneWidget);
      await tester.tap(find.widgetWithText(NavigationDestination, 'Ajustes'));
      await tester.pumpAndSettle();
      expect(model.screen, 'Ajustes');
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Plan y pagos de VetDosis'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Plan y pagos de VetDosis'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Exportación y respaldo'),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Exportación y respaldo'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
