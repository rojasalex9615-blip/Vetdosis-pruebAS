import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/emergency_workspace.dart';

void main() {
  testWidgets('history remains visible and failed save can be retried', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final attempts = <Map<String, Object>>[];
    await tester.pumpWidget(MaterialApp(home: EmergencyWorkspace(
      patientName: 'Paciente de prueba', species: 'Canino',
      history: const [{'kind': 'assessment', 'observed_at': '2026-01-01', 'payload': 'Historial previo'}],
      saveEvent: (event) async {
        attempts.add(event);
        if (attempts.length == 1) throw StateError('Network');
      },
    )));
    expect(find.textContaining('Historial previo'), findsOneWidget);
    await tester.tap(find.text('Ingreso y triaje'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Motivo sintético');
    await tester.tap(find.text('Continuar con borrador'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sincronizar pendientes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pendientes: 1'), findsOneWidget);
    await tester.tap(find.text('Sincronizar pendientes'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pendientes: 0'), findsOneWidget);
    expect(attempts.length, 2);
    expect(identical(attempts.first, attempts.last), isTrue);
  });
}
