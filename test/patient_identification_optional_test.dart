import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_identification.dart';
import 'package:vetdosis_pro/modules/patients/presentation/patient_identification_screen.dart';

class _Repository implements PatientIdentificationRepository {
  final writes = <Map<String, String>>[];

  @override
  Future<({int version, Map<String, String> fields})> readIdentification(
    String clinic,
    String patient,
  ) async => (version: 0, fields: <String, String>{});

  @override
  Future<void> saveIdentification(
    String clinic,
    String patient,
    Map<String, String> fields,
    int expectedVersion,
  ) async {
    expect([clinic, patient, expectedVersion], ['qa-clinic', 'qa-pet', 0]);
    writes.add(Map.of(fields));
  }
}

void main() {
  testWidgets('Leaving all identity fields blank needs no write', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(500, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push<bool>(
                context,
                MaterialPageRoute<bool>(
                  builder: (_) => PatientIdentificationScreen(
                    repository: repository,
                    clinic: 'qa-clinic',
                    patient: 'qa-pet',
                  ),
                ),
              ),
              child: const Text('Abrir ficha'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir ficha'));
    await tester.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Guardar identificación');
    await tester.ensureVisible(button);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    expect(repository.writes, isEmpty);

    final color = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.labelText == 'Color',
    );
    await tester.ensureVisible(color);
    await tester.enterText(color, ' café ');
    await tester.pumpAndSettle();
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(repository.writes, [
      {'coat_color': 'café'},
    ]);
  });
}
