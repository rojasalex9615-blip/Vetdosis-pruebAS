import 'package:vetdosis_pro/modules/operations/presentation/appointment_booking_panel.dart';
import 'package:vetdosis_pro/modules/welcome/domain/product_catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/glow_period_selector.dart';
import 'package:vetdosis_pro/modules/operations/domain/booking_calendar.dart';
import 'package:vetdosis_pro/modules/operations/presentation/appointment_calendar.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/operations/presentation/operations_screen.dart';
import 'agenda_permission_test.dart' show PermissionAgendaFake;

class BookingFixture implements AppointmentBookingRepository {
  bool fail = false;
  final months = <DateTime>[];
  Map<String, dynamic>? saved;
  final today = DateUtils.dateOnly(DateTime.now());
  @override
  Future<Map<String, dynamic>> bookingCalendar(
    String clinic,
    DateTime month,
    String? professional,
  ) async {
    months.add(month);
    if (fail) throw StateError('access_denied');
    return {
      'config': {
        'revision': 1,
        'timezone': 'America/Mexico_City',
        'week': {
          '1': {
            'open': '09:00',
            'close': '18:00',
            'start': '10:00',
            'end': '17:00',
          },
        },
      },
      'today':
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}',
      'can_read': true,
      'can_configure': true,
      'days': [],
    };
  }

  @override
  Future<void> saveBookingHours(
    String clinic,
    Map<String, dynamic> config,
    int revision,
    String operation,
  ) async {
    saved = config;
  }
}

class _MaskedMemberBookingFixture extends PermissionAgendaFake
    implements AppointmentBookingRepository {
  final booking = BookingFixture();

  @override
  Future<Map<String, dynamic>> bookingCalendar(
    String clinic,
    DateTime month,
    String? professional,
  ) => booking.bookingCalendar(clinic, month, professional);

  @override
  Future<void> saveBookingHours(
    String clinic,
    Map<String, dynamic> config,
    int revision,
    String operation,
  ) => booking.saveBookingHours(clinic, config, revision, operation);
}

void main() {
  testWidgets(
    'Agenda renders with masked member role and no visible staff name',
    (t) async {
      final repo = _MaskedMemberBookingFixture();
      repo.response['appointments'] = <Map<String, dynamic>>[];
      repo.response['members'] = [
        {'user_id': 'u1', 'role': 'member', 'display_name': null},
      ];
      repo.response['people'] = <Map<String, dynamic>>[];
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OperationsScreen(
                repository: repo,
                member: const ClinicMembership(
                  clinicId: 'c1',
                  clinicName: 'Synthetic',
                  userId: 'u1',
                  role: ClinicRole.admin,
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('Calendario'), findsOneWidget);
      expect(find.text('No hay citas registradas.'), findsOneWidget);
      expect(
        t.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Agendar cita'),
        ).onPressed,
        isNull,
      );
      await t.ensureVisible(find.text('Calendario'));
      await t.tap(find.text('Calendario'));
      await t.pumpAndSettle();
      expect(find.byType(AppointmentCalendar), findsOneWidget);
      expect(find.text('Integrante · u1', skipOffstage: false), findsWidgets);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
  );

  test('Annual launch and regular prices equal ten monthly payments', () {
    expect(launchOffers.map((p) => p.launchAnnualPesos).toList(), [
      500,
      1000,
      3000,
    ]);
    expect(launchOffers.map((p) => p.regularAnnualPesos).toList(), [
      990,
      1990,
      4990,
    ]);
  });
  testWidgets(
    'Opening and service hours save independently and month browsing survives refresh',
    (t) async {
      final repo = BookingFixture();
      Widget screen() => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AppointmentBookingPanel(
              repository: repo,
              clinic: 'synthetic',
              people: const {'p': 'Responsable docente'},
              appointments: const [],
              selectedDay: repo.today,
              onDateChanged: (_) {},
            ),
          ),
        ),
      );
      await t.pumpWidget(screen());
      await t.pumpAndSettle();
      await t.tap(find.text('Configurar apertura y horario de servicios'));
      await t.pumpAndSettle();
      expect(find.text('Apertura: 09:00'), findsOneWidget);
      expect(find.text('Inicio de servicios: 10:00'), findsOneWidget);
      final save = find.text('Guardar horario compartido');
      await t.scrollUntilVisible(
        save,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(save);
      await t.pumpAndSettle();
      expect((repo.saved!['week'] as Map)['1'], {
        'open': '09:00',
        'close': '18:00',
        'start': '10:00',
        'end': '17:00',
      });
      await t.ensureVisible(find.byTooltip('Mes siguiente'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Mes siguiente'));
      await t.pumpAndSettle();
      final browsed = DateTime(repo.today.year, repo.today.month + 1);
      expect(repo.months.last, browsed);
      await t.pumpWidget(screen());
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 31));
      await t.pumpAndSettle();
      expect(repo.months.last, browsed);
      await t.pumpWidget(const SizedBox());
    },
  );

  test(
    'Period windows cross month/year boundaries without fixed-day approximations',
    () {
      final now = DateTime(2026, 1, 3, 15);
      final six = ViewPeriod.sixMonths.window(now);
      expect(six.start, DateTime(2025, 8, 1));
      expect(six.end, DateTime(2026, 1, 4));
      expect(ViewPeriod.week.window(now).start, DateTime(2025, 12, 29));
      expect(ViewPeriod.month.includes(DateTime(2026, 2, 1), now), false);
      expect(
        ViewPeriod.today.includes(DateTime(2026, 1, 3, 23, 59), now),
        true,
      );
    },
  );
  test(
    'Partial-hour gaps stay available even without a complete hourly slot',
    () {
      final day = BookingDay.read({
        'free': 0,
        'total': 1,
        'booked': 1,
        'slots': [
          {
            'start': '2026-11-28T16:00:00Z',
            'end': '2026-11-28T17:00:00Z',
            'free': false,
            'label': '10:00',
          },
        ],
        'available_minutes': 30,
        'maximum_free_minutes': 30,
        'free_windows': [
          {
            'start': '2026-11-28T16:30:00Z',
            'end': '2026-11-28T17:00:00Z',
            'label': '10:30–11:00',
          },
        ],
      });
      expect(day.hasAvailability, true);
      expect(day.limited, true);
      expect(day.label, contains('30 min'));
      expect(
        () =>
            BookingDay.read({'free': 2, 'total': 1, 'booked': 1, 'slots': []}),
        throwsFormatException,
      );
    },
  );
  for (final brightness in Brightness.values) {
    testWidgets(
      'Calendar keeps day selection, month browsing and loaded counts at 320dp in $brightness',
      (t) async {
        t.view.physicalSize = const Size(320, 1600);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        DateTime? selected;
        DateTime? browsed;
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: AppointmentCalendar(
                    appointments: [
                      {'starts_at': '2026-11-28T10:00:00', 'state': 'agendado'},
                      {
                        'starts_at': '2026-11-28T11:00:00',
                        'state': 'cancelado',
                      },
                    ],
                    selectedDay: DateTime(2026, 11, 28),
                    today: DateTime(2026, 11, 28),
                    firstDate: DateTime(2026, 6),
                    lastDate: DateTime(2027),
                    onDateChanged: (v) => selected = v,
                    onMonthChanged: (v) => browsed = v,
                  ),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.textContaining('1 cita activa consultada'), findsOneWidget);
        await t.tap(find.byKey(const ValueKey('calendar-day-2026-11-29')));
        await t.pump();
        expect(selected, DateTime(2026, 11, 29));
        await t.tap(find.byTooltip('Mes siguiente'));
        await t.pumpAndSettle();
        expect(browsed, DateTime(2026, 12));
        await t.tap(find.text('Ir a hoy'));
        await t.pumpAndSettle();
        expect(browsed, DateTime(2026, 11));
        expect(
          find.byKey(const ValueKey('calendar-day-2026-11-28')),
          findsOneWidget,
        );
        expect(t.takeException(), isNull);
      },
    );
  }
}
