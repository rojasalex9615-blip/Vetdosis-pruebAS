import 'agenda_permission_test.dart' show PermissionAgendaFake;
import 'package:vetdosis_pro/modules/operations/domain/operations_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/ai/domain/local_action.dart';
import 'package:vetdosis_pro/modules/operations/presentation/appointment_message_screen.dart';
import 'package:vetdosis_pro/modules/operations/presentation/operations_screen.dart';
import 'package:vetdosis_pro/modules/prescribing/presentation/rx_entry_screen.dart';
import 'agenda_capture_test.dart' show member, AgendaFake;
import 'assisted_workflows_test.dart' show ContactFake;

class BookFake extends AgendaFake implements ServiceContactRepository {
  final contacts = ContactFake();
  @override
  Future<Map<String, dynamic>> appointmentContact(
    String clinic,
    String appointment,
  ) async {
    expect(appointment, 'a1');
    return {
      ...await contacts.appointmentContact(clinic, appointment),
      'starts_local': '2030-01-01 12:00',
    };
  }

  @override
  Future<void> saveServiceContact(
    String clinic,
    String owner,
    String purpose,
    bool whatsapp,
    bool email,
    String source,
  ) async => fail('Unexpected consent change');

  int writes = 0;
  bool reject = true;
  @override
  Future<void> write(
    String clinic,
    String action,
    Map<String, dynamic> data,
    String operation,
  ) async {
    if (reject) throw StateError('denied');
    writes++;
  }
}

void main() {
  final now = DateTime(2029, 12, 31, 15);
  LocalAction parse(String s) => LocalAction.parse(s, now: now)!;
  test('Spanish appointments preserve names, time and explicit intent', () {
    final a = parse(
      'Agenda una revisión para Luna mañana a las 10 y prepara un recordatorio.',
    );
    expect(a.target, LocalTarget.book);
    expect(a.appointment!.name, 'Luna');
    expect(a.appointment!.start, DateTime(2030, 1, 1, 10));
    expect(a.appointment!.reminder, true);
    expect(a.appointment!.kind, isNull);
    expect(a.appointment!.notes, 'Revisión');
    final b = parse(
      'Quiero agendar una consulta para Lúa Pérez pasado mañana a las 4:15 pm',
    ).appointment!;
    expect(b.start, DateTime(2030, 1, 2, 16, 15));
    expect(b.kind, 'consulta');
    expect(b.name, 'Lúa Pérez');
    expect(parse('Prepara un recordatorio para Luna').query, 'Luna');
    expect(parse('Agenda de mañana').target, LocalTarget.agenda);
    expect(LocalAction.parse('¿Cómo agendo una cita?'), isNull);
    expect(parse('Prepara una cita').appointment!.start, isNull);
    for (final s in [
      'hoy a las 10',
      'mañana a las 25',
      'mañana 11:70',
      'mañana 13 pm',
      'jueves',
      'mañana a las 10 con recordatorio 2 h antes',
    ]) {
      expect(
        parse('Programa una cita para Luna $s').appointment!.problem,
        isNotNull,
        reason: s,
      );
    }
  });
  testWidgets('Read-only access cannot start an assisted booking', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: OperationsScreen(
              repository: PermissionAgendaFake(),
              member: member,
              initialAppointment: parse(
                'Agenda una cita para Luna',
              ).appointment,
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(
      t
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Revisar cita'),
          )
          .onPressed,
      isNull,
    );
  });
  testWidgets(
    'Book only after review, use final patient and time, retry failed save',
    (t) async {
      final repo = BookFake();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: OperationsScreen(
                repository: repo,
                member: member,
                initialAppointment: parse(
                  'Agenda una consulta para Luna mañana a las 10 con recordatorio',
                ).appointment,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.text('Revisar cita'));
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'Luna',
      );
      await t.pageBack();
      await t.pumpAndSettle();
      expect(repo.writes, 0);
      expect(find.text('Cerrar recordatorio'), findsNothing);
      await t.tap(find.text('Revisar cita'));
      await t.pumpAndSettle();
      await t.tap(find.text('Paciente ficticio'));
      await t.pumpAndSettle();
      final form = t.widget<RxEntryScreen>(find.byType(RxEntryScreen));
      expect(form.initial['patient_id'], 'p1');
      expect(form.initial['kind'], 'consulta');
      expect(form.initial['professional_id'], isNull);
      expect(
        DateTime.parse(form.initial['starts_at']).toLocal(),
        DateTime(2030, 1, 1, 10),
      );
      final edited = {
        ...form.initial,
        'professional_id': 'u1',
        'starts_at': '2030-01-01T12:00:00Z',
      };
      await expectLater(form.submit(edited, 'test'), throwsFormatException);
      expect(repo.writes, 0);
      repo.reject = false;
      await form.submit(edited, 'test');
      Navigator.of(t.element(find.byType(RxEntryScreen))).pop(true);
      await t.pumpAndSettle();
      expect(repo.writes, 1);
      expect(find.text('Citas de Paciente ficticio'), findsOneWidget);
      expect(find.text('Cerrar recordatorio'), findsOneWidget);
      expect(find.text('Revisar cita'), findsNothing);
      expect(repo.contacts.reads, 0);
      final review = find.text('Revisar recordatorio');
      await t.ensureVisible(review);
      await t.pumpAndSettle();
      await t.tap(review);
      await t.pumpAndSettle();
      expect(repo.contacts.reads, 1);
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('appointment-message')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        t
            .widget<TextField>(
              find.byKey(const ValueKey('appointment-message')),
            )
            .controller!
            .text,
        contains('2030-01-01 12:00'),
      );
    },
  );
  testWidgets(
    'Local reminder uses verified appointment time and starts unreviewed',
    (t) async {
      final repo = ContactFake();
      await t.pumpWidget(
        MaterialApp(
          home: AppointmentMessageScreen(
            repository: repo,
            member: member,
            appointment: 'a1',
            localReminder: true,
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.scrollUntilVisible(
        find.byKey(const ValueKey('appointment-message')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        t
            .widget<TextField>(
              find.byKey(const ValueKey('appointment-message')),
            )
            .controller!
            .text,
        contains('2026-10-22 12:00 (UTC)'),
      );
      await t.scrollUntilVisible(
        find.byType(CheckboxListTile),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        t.widget<CheckboxListTile>(find.byType(CheckboxListTile).last).value,
        false,
      );
      expect(repo.reads, 1);
    },
  );
}
