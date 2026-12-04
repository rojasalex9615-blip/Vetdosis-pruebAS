import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_models.dart';
import 'package:vetdosis_pro/modules/hospital/presentation/hospital_monitoring_screen.dart';

void main() {
  const member = ClinicMembership(
    clinicId: 'clinic-1',
    clinicName: 'Clínica',
    userId: 'user-1',
    role: ClinicRole.auxiliar,
  );
  final stay = HospitalStay(
    id: 'stay-1',
    clinicId: 'clinic-1',
    patientId: 'patient-1',
    patientName: 'Luna',
    species: 'Canino',
    cage: 'A1',
    admittedAt: DateTime.utc(2026, 1, 1),
    version: 1,
  );

  testWidgets('consulta histórica sin permiso de escritura no guarda', (
    tester,
  ) async {
    var loads = 0;
    var writes = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: HospitalMonitoringScreen(
          stay: stay,
          member: member,
          loadRows: () async {
            loads++;
            return [
              {
                'kind': 'observation',
                'code': 'T19-01',
                'observed_at': '2026-01-02T00:00:00Z',
                'status': 'measured',
                'value': '38',
                'unit': '°C',
              },
            ];
          },
          append: (payload, operationId) async {
            writes++;
          },
          contextIsCurrent: () => true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(loads, 1);
    expect(find.text('Luna · Canino'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('T19-01'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('T19-01'), findsOneWidget);
    final save = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Guardar registro'),
    );
    expect(save.onPressed, isNull);
    expect(writes, 0);
  });
}
