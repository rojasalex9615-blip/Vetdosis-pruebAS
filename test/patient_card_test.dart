import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_models.dart';
import 'package:vetdosis_pro/modules/patients/presentation/patient_catalog.dart';

VetPatient patient({
  String name = 'Rex DEMO',
  String? birthDate,
  String species = 'Canino',
  String breed = 'Mestizo',
}) => VetPatient(
  id: 'p1',
  clinicId: 'c1',
  name: name,
  species: species,
  breed: breed,
  sex: 'macho',
  birthDate: birthDate,
);

PatientEvent weightEvent(String kg, String date, {String id = 'w'}) =>
    PatientEvent(
      id: id,
      kind: EventKind.weight,
      data: {'kg': kg, 'date': date},
      createdAt: DateTime.parse(date),
      createdBy: 'mvz',
    );

Widget host(Widget child, {double scale = 1, Brightness brightness = Brightness.light}) =>
    MaterialApp(
      theme: ThemeData(brightness: brightness),
      builder: (context, inner) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: inner!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  group('patientAgeLabel', () {
    final today = DateTime(2026, 12, 10);

    test('Años, meses y días; no inventa si falta la fecha', () {
      expect(patientAgeLabel('2020-05-10', today: today), '6 años');
      expect(patientAgeLabel('2026-01-10', today: today), '11 meses');
      expect(patientAgeLabel('2026-12-01', today: today), '9 días');
      expect(patientAgeLabel(null), isNull);
      expect(patientAgeLabel(''), isNull);
      expect(patientAgeLabel('no-es-fecha'), isNull);
      expect(patientAgeLabel('2026-12-31', today: today), isNull);
    });

    test('Singular para un año y un mes', () {
      expect(patientAgeLabel('2025-12-10', today: today), '1 año');
      expect(patientAgeLabel('2026-11-10', today: today), '1 mes');
    });
  });

  group('lastRecordedWeight', () {
    test('Elige el peso más reciente y descarta valores inválidos', () {
      final events = [
        weightEvent('10', '2026-01-01', id: 'a'),
        weightEvent('12,5', '2026-03-01', id: 'b'),
        weightEvent('0', '2026-05-01', id: 'c'),
        weightEvent('abc', '2026-06-01', id: 'd'),
      ];
      final last = lastRecordedWeight(events);
      expect(last, isNotNull);
      expect(last!.kg, closeTo(12.5, 1e-9));
      expect(last.on, DateTime(2026, 3, 1));
    });

    test('Sin pesos válidos devuelve null (no inventa)', () {
      expect(lastRecordedWeight(const []), isNull);
      expect(lastRecordedWeight([weightEvent('x', '2026-01-01')]), isNull);
    });
  });

  testWidgets('La tarjeta muestra edad y peso con fecha sin perder el acceso', (
    tester,
  ) async {
    var opened = false;
    await tester.pumpWidget(
      host(
        PatientCatalogTile(
          patient: patient(name: 'Rex', birthDate: '2020-05-10'),
          selected: false,
          ownerName: 'Tutora DEMO',
          lastWeightKg: 12.5,
          lastWeightOn: DateTime(2026, 3, 1),
          onTap: () => opened = true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Rex'), findsOneWidget);
    expect(find.textContaining('Canino · Mestizo'), findsOneWidget);
    expect(find.textContaining('Edad:'), findsOneWidget);
    expect(find.textContaining('Último peso: 12.5 kg'), findsOneWidget);
    expect(find.textContaining('mar 2026'), findsOneWidget);
    expect(find.text('Tutor:'), findsOneWidget);
    expect(find.text('Tutora DEMO'), findsOneWidget);

    await tester.tap(find.text('Rex'));
    await tester.pumpAndSettle();
    expect(opened, isTrue, reason: 'El acceso al expediente se conserva.');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Sin datos no inventa edad ni peso', (tester) async {
    await tester.pumpWidget(
      host(
        PatientCatalogTile(patient: patient(), selected: false),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Edad:'), findsNothing);
    expect(find.textContaining('Último peso'), findsNothing);
    expect(find.text('Tutor:'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Nombres largos y texto aumentado no desbordan en ambos temas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final brightness in [Brightness.light, Brightness.dark]) {
      await tester.pumpWidget(
        host(
          PatientCatalogTile(
            patient: patient(
              name: 'Rex Maximiliano de la Torre y del Castillo DEMO',
              birthDate: '2020-05-10',
            ),
            selected: true,
            ownerName: 'Tutora con un nombre bastante largo para probar',
            lastWeightKg: 42.75,
            lastWeightOn: DateTime(2026, 11, 2),
            onTap: () {},
          ),
          scale: 2,
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('El expediente muestra edad y último peso con fecha', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        PatientIdentity(
          patient: patient(birthDate: '2021-06-01'),
          lastWeightKg: 8.2,
          lastWeightOn: DateTime(2026, 2, 14),
          ownerName: 'Tutora DEMO',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Edad:'), findsOneWidget);
    expect(find.textContaining('Último peso: 8.2 kg'), findsOneWidget);
    expect(find.text('Tutor:'), findsOneWidget);
    expect(find.text('Tutora DEMO'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
