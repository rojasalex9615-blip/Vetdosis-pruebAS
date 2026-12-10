import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_activity.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_chronology.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_models.dart';
import 'package:vetdosis_pro/modules/patients/presentation/patient_chronology_screen.dart';

const patient = VetPatient(
  id: 'p1',
  clinicId: 'c1',
  name: 'Luna',
  species: 'Gato',
  breed: '',
  sex: 'Hembra',
);

void main() {
  final event = PatientEvent(
    id: 'e1',
    kind: EventKind.soap,
    data: const {'date': '2026-12-08', 'reason': 'Control'},
    createdAt: DateTime.utc(2026, 12, 8),
    createdBy: 'u1',
  );
  final activity = PatientActivitySnapshot(
    day: '2026-12-10',
    timezone: 'America/Mexico_City',
    serverTime: DateTime.utc(2026, 12, 10),
    hospitalAllowed: true,
    appointmentsAllowed: true,
    items: const [
      PatientActivity(
        patientId: 'p2',
        recordId: 'a2',
        kind: PatientActivityKind.consultation,
        detail: 'Otro paciente',
        localTime: '13:00',
        responsible: 'u1',
      ),
      PatientActivity(
        patientId: 'p1',
        recordId: 'a1',
        kind: PatientActivityKind.consultation,
        detail: 'En atención',
        localTime: '12:00',
        responsible: 'u1',
      ),
    ],
  );

  test('combina fuentes existentes por fecha sin mezclar pacientes', () {
    final rows = patientChronology(
      events: [event],
      patientId: 'p1',
      activity: activity,
    );
    expect(rows, hasLength(2));
    expect(rows.first.activity?.recordId, 'a1');
    expect(rows.last.event?.id, 'e1');
    expect(rows.where((row) => row.activity?.patientId == 'p2'), isEmpty);
  });

  testWidgets('muestra origen y respeta permiso para abrir actividad', (
    tester,
  ) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: PatientChronologyScreen(
          patient: patient,
          events: [event],
          activity: activity,
          canOpenActivity: (_) => false,
          onOpenActivity: (_, _) async {
            opened = true;
          },
        ),
      ),
    );
    expect(find.textContaining('Actividad de hoy'), findsWidgets);
    expect(find.textContaining('Expediente clínico'), findsOneWidget);
    expect(find.textContaining('Otro paciente'), findsNothing);
    final tile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'En atención').first,
    );
    expect(tile.onTap, isNull);
    expect(opened, isFalse);
  });

  testWidgets('abre detalle del evento sin cambiar de paciente', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PatientChronologyScreen(
          patient: patient,
          events: [event],
          activity: activity,
        ),
      ),
    );
    await tester.tap(find.text('Consulta SOAP'));
    await tester.pumpAndSettle();
    expect(find.text('Motivo: Control'), findsOneWidget);
    expect(find.text('Registrado por: u1'), findsOneWidget);
    expect(find.textContaining('Otro paciente'), findsNothing);
  });
}
