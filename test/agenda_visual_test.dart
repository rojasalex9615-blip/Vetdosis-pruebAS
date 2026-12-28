import 'package:vetdosis_pro/modules/operations/presentation/appointment_calendar.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'support/fake_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/operations/presentation/operations_screen.dart';
import 'package:vetdosis_pro/modules/operations/presentation/appointment_summary.dart';
import 'package:vetdosis_pro/vet_ui.dart';
import 'agenda_permission_test.dart' show PermissionAgendaFake;

void main() {
  test('appointment kinds have clear Spanish display labels', () {
    expect(appointmentKindLabel('estetica'), 'Estética / baño / peluquería');
    expect(appointmentKindLabel('cirugia'), 'Cirugía');
    expect(appointmentKindLabel('hospital_visita'), 'Visita de hospitalizado');
  });
  for (final brightness in Brightness.values) {
    testWidgets(
      'Agenda keeps read-only actions and empty state in $brightness',
      (tester) async {
        tester.view.physicalSize = const Size(320, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final core = CoreViewModel(
          SettingsRepository(),
          AppSettings(visualStyle: 'neu'),
        );
        final fake = PermissionAgendaFake();
        fake.response['appointments'] = <Map<String, dynamic>>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: VetDosisApp(model: core).theme(brightness),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: OperationsScreen(
                    repository: fake,
                    member: const ClinicMembership(
                      clinicId: 'c1',
                      clinicName: 'Espacio de prueba',
                      userId: 'u1',
                      role: ClinicRole.admin,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Agenda y citas'), findsNWidgets(2));
        expect(
          find.widgetWithText(ChoiceChip, 'Agenda y citas'),
          findsOneWidget,
        );
        expect(find.text('No hay citas registradas.'), findsOneWidget);
        expect(find.byType(VetCard), findsWidgets);
        final button = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Agendar cita'),
        );
        expect(button.onPressed, isNull);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
        core.dispose();
      },
    );
  }
  testWidgets(
    'Mobile week and first visit fit, time order does not change source rows',
    (tester) async {
      tester.view.physicalSize = const Size(360, 620);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final fake = PermissionAgendaFake();
      final day = DateUtils.dateOnly(DateTime.now());
      fake.response['sections'] = {
        'appointments': true,
        'tasks': true,
        'notices': true,
      };
      final rows = [
        for (final hour in [11, 9])
          {
            'id': 'visit-$hour',
            'patient_name': 'Paciente $hour',
            if (hour == 9) 'patient_species': 'Canino',
            'kind': 'consulta',
            'patient_id': null,
            'starts_at': day.add(Duration(hours: hour)).toIso8601String(),
            'state': 'agendado',
            'version': 1,
          },
      ];
      fake.response['appointments'] = rows;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: OperationsScreen(
                repository: fake,
                member: const ClinicMembership(
                  clinicId: 'c1',
                  clinicName: 'Demo',
                  userId: 'u1',
                  role: ClinicRole.admin,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final monday = DateTime(day.year, day.month, day.day - day.weekday + 1);
      for (var i = 0; i < 7; i++) {
        final date = DateTime(monday.year, monday.month, monday.day + i);
        expect(find.text('${date.day}').hitTestable(), findsOneWidget);
      }
      final species = find.byTooltip('Canino');
      final patient = tester.getCenter(find.text('Paciente 9'));
      expect(species, findsOneWidget);
      expect(tester.getCenter(species).dy, closeTo(patient.dy, 1));
      expect(tester.getCenter(species).dx, lessThan(patient.dx));
      expect(find.text('Paciente 9').hitTestable(), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Paciente 9')).dy,
        lessThan(tester.getTopLeft(find.text('Paciente 11')).dy),
      );
      expect(find.text('Consulta'), findsNWidgets(2));
      expect(rows.first['id'], 'visit-11');
      await tester.tap(find.byTooltip('Cambiar sección'));
      await tester.pumpAndSettle();
      expect(find.text('Avisos'), findsOneWidget);
      expect(find.text('Servicios'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Only active appointment days have a weekly marker', (t) async {
    final fake = PermissionAgendaFake();
    final monday = DateTime(2026, 12, 21);
    fake.response['appointments'] = [
      for (final state in ['agendado', 'cancelado'])
        {
          'id': state,
          'patient_name': 'Demo',
          'kind': 'consulta',
          'starts_at': DateTime(2026, 12, state == 'agendado' ? 21 : 22, 9)
              .toIso8601String(),
          'state': state,
          'version': 1,
        },
    ];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: OperationsScreen(
            initialDay: monday,
            repository: fake,
            member: const ClinicMembership(
              clinicId: 'c1',
              clinicName: 'Demo',
              userId: 'u1',
              role: ClinicRole.admin,
            ),
          ),
        ),
      ),
    ));
    await t.pumpAndSettle();
    final marked = find.byWidgetPredicate((w) =>
        w is Semantics && (w.properties.label ?? '').endsWith('con citas'));
    expect(marked, findsOneWidget);
    expect(find.descendant(of: marked, matching: find.text('21')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Status and date filters compose without changing appointments', (
    tester,
  ) async {
    final fake = PermissionAgendaFake();
    final today = DateTime.now();
    Map<String, dynamic> row(String id, String state, DateTime date) => {
      'id': id,
      'patient_name': id,
      'kind': 'consulta',
      'patient_id': null,
      'starts_at': date.toIso8601String(),
      'ends_at': date.add(const Duration(hours: 1)).toIso8601String(),
      'state': state,
      'version': 1,
    };
    fake.response['appointments'] = [
      row('Hoy agendada', 'agendado', today),
      row('Hoy atención', 'en_atencion', today),
      row('Mañana atención', 'en_atencion', today.add(const Duration(days: 1))),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OperationsScreen(
              repository: fake,
              member: const ClinicMembership(
                clinicId: 'c1',
                clinicName: 'Demo',
                userId: 'u1',
                role: ClinicRole.admin,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 citas para hoy · 3 citas cargadas'), findsOneWidget);
    await tester.ensureVisible(find.text('Filtros'));
    await tester.tap(find.text('Filtros'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('En atención (2)'));
    await tester.tap(find.text('En atención (2)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hoy agendada'), findsNothing);
    expect(find.textContaining('Hoy atención'), findsOneWidget);
    expect(find.textContaining('Mañana atención'), findsOneWidget);
    final todayButton = find.widgetWithText(TextButton, 'Hoy');
    await tester.ensureVisible(todayButton);
    await tester.tap(todayButton);
    await tester.pumpAndSettle();
    expect(find.textContaining('Hoy atención'), findsOneWidget);
    expect(find.textContaining('Mañana atención'), findsNothing);
    expect(find.textContaining('Hoy agendada'), findsNothing);
    await tester.ensureVisible(find.text('Calendario'));
    await tester.tap(find.text('Calendario'));
    await tester.pumpAndSettle();
    tester
        .widget<AppointmentCalendar>(find.byType(AppointmentCalendar))
        .onDateChanged(today);
    await tester.pumpAndSettle();
    expect(find.textContaining('Mañana atención'), findsNothing);
    await tester.ensureVisible(find.text('Canceladas (0)'));
    await tester.tap(find.text('Canceladas (0)'));
    await tester.pumpAndSettle();
    expect(
      find.text('No hay citas con ese estado para la selección actual.'),
      findsOneWidget,
    );
    expect((fake.response['appointments'] as List).length, 3);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'Authenticated home and agenda headers fit compact large-text screens',
    (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final repo = FakeAuth();
      final auth = AuthViewModel(repo);
      await auth.start();
      final core = CoreViewModel(SettingsRepository(), const AppSettings());
      for (final page in ['Inicio', 'Agenda']) {
        core.navigate(page);
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: CoreShell(
              model: core,
              auth: auth,
              operations: PermissionAgendaFake(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: page);
      }
      await tester.pumpWidget(const SizedBox());
      core.dispose();
      auth.dispose();
      await repo.controller.close();
    },
  );
}
