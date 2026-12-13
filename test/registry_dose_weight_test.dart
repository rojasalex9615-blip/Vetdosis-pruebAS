import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_repository.dart';
import 'package:vetdosis_pro/modules/doses/data/catalog_repository.dart';
import 'package:vetdosis_pro/modules/doses/domain/catalog.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/registry_dose_weight_picker.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_models.dart';
import 'package:vetdosis_pro/modules/patients/domain/registry_dose_weight.dart';
import 'dose_test.dart' show fixture;
import 'patients_test.dart' show FakePatients;
import 'support/fake_auth.dart';

const dog = VetPatient(
  id: 'a',
  clinicId: 'qa',
  name: 'Paciente ficticio del padrón',
  species: 'Perro',
  breed: '',
  sex: 'sin especificar',
);
const cat = VetPatient(
  id: 'b',
  clinicId: 'qa',
  name: 'Otro paciente ficticio',
  species: 'Gato',
  breed: '',
  sex: 'sin especificar',
);

PatientEvent event(String id, String date, String kg, {String? unit}) =>
    PatientEvent(
      id: id,
      kind: EventKind.weight,
      data: {'date': date, 'kg': kg, if (unit != null) 'unit': unit},
      createdAt: DateTime.utc(2026, 12, 12),
      createdBy: 'QA',
    );

final now = DateTime(2026, 12, 13);
final validEvent = event('one', '2026-12-12', '10');
RegistryDoseWeight selected(VetPatient patient) =>
    RegistryDoseWeight.latest(patient, [validEvent], today: now)!;

class QuickFixture implements CatalogRepository {
  @override
  Future<DoseCatalog> load() async {
    final data = fixture();
    final original = (data['farmacos'][0] as Map).cast<String, dynamic>();
    data['farmacos'] = [
      {
        ...original,
        'farmaco': 'Ficha canina de QA',
        'especie': 'Canino',
        'max': '1',
      },
      {
        ...original,
        'id': 'feline',
        'farmaco': 'Ficha felina de QA',
        'especie': 'Gato',
        'max': '1',
      },
    ];
    return DoseCatalog.parse(jsonEncode(data));
  }
}

Finder textField(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

class RegistryRepository extends FakePatients implements PatientWeightReader {
  final scopes = <String>[];

  @override
  Future<List<VetPatient>> weightPatients(String clinicId) async {
    scopes.add('roster:$clinicId');
    return [dog, cat];
  }

  @override
  Future<VetPatient?> weightPatient(String clinicId, String patientId) async {
    scopes.add('one:$clinicId/$patientId');
    return patientId == dog.id ? dog : null;
  }

  @override
  Future<List<PatientEvent>> weights(String clinicId, String patientId) async {
    scopes.add('weight:$clinicId/$patientId');
    return [validEvent];
  }
}

void main() {
  test(
    'latest uses explicit kg and date, rejects ambiguity and future values',
    () {
      final result = RegistryDoseWeight.latest(dog, [
        event('old', '2026-12-11', '9,25'),
        validEvent,
        event('bad', '2026-12-13', '20', unit: 'lb'),
        event('tomorrow', '2026-12-14', '11'),
      ], today: now)!;
      expect(result.kg, '10');
      expect(result.date, '2026-12-12');
      expect(result.matchesSpecies('Caninos'), isTrue);
      expect(result.matchesSpecies('Perros adultos'), isFalse);
      expect(result.matchesSpecies(cat.species), isFalse);
      expect(
        RegistryDoseWeight.latest(dog, [
          validEvent,
          event('tie', '2026-12-12', '11'),
        ], today: now),
        isNull,
      );
      expect(result.sameMeasurement(selected(cat)), isFalse);
      expect(
        result.sameMeasurement(
          RegistryDoseWeight.latest(dog, [
            event('one', '2026-12-12', '11'),
          ], today: now)!,
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'picker reads only the selected patient and clears on revocation',
    (t) async {
      final session = ChangeNotifier();
      var current = true;
      final reads = <String>[];
      await t.pumpWidget(
        MaterialApp(
          home: RegistryDoseWeightPicker(
            loadPatients: () async => [dog, cat],
            loadWeight: (p) async {
              reads.add(p.id);
              return selected(p);
            },
            current: () => current,
            session: session,
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(reads, isEmpty);
      await tap(t, find.text(dog.name));
      expect(reads, ['a']);
      expect(find.text('Peso registrado: 10 kg · 2026-12-12'), findsOneWidget);
      expect(find.text('Confirmar este peso'), findsOneWidget);
      current = false;
      // Same notification shape used by the existing session/permission guard.
      // ignore: invalid_use_of_protected_member
      session.notifyListeners();
      await t.pumpAndSettle();
      expect(find.text('Confirmar este peso'), findsNothing);
      expect(find.text(dog.name), findsNothing);
      await t.pumpWidget(const SizedBox.shrink());
      session.dispose();
    },
  );

  testWidgets('quick dose locks the weight and blocks if the registry changes', (
    t,
  ) async {
    var checks = 0;
    var current = true;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DoseScreen(
              quick: true,
              repository: QuickFixture(),
              clinicId: 'qa',
              userId: 'qa-mvz',
              onChooseRegistryWeight: () async => selected(dog),
              validateRegistryWeight: (_) async {
                checks++;
                return current;
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await tap(t, find.text('Elegir paciente del padrón'));
    expect(checks, 1);
    expect(find.text(dog.name, findRichText: true), findsNothing);
    expect(find.textContaining(dog.name), findsOneWidget);
    expect(find.text('Ficha felina de QA'), findsNothing);
    await tap(t, find.text('Ficha canina de QA'));
    await tap(t, find.byType(DropdownButtonFormField<Presentation>));
    await tap(t, find.textContaining('Marca ficticia').last);
    expect(t.widget<TextField>(textField('Peso (kg)')).readOnly, isTrue);
    expect(t.widget<TextField>(textField('Peso (kg)')).controller?.text, '10');
    await tap(t, find.text('Calcular'));
    expect(checks, 2);
    expect(
      find.text(
        'Resultado aritmético. La visualización se aproxima; '
        'los límites se evalúan con valores exactos. No equivale a validación clínica.',
      ),
      findsOneWidget,
    );
    current = false;
    await tap(t, find.text('Calcular'));
    expect(checks, 3);
    expect(find.textContaining('peso del expediente cambió'), findsOneWidget);
    expect(find.text('Dosis efectiva'), findsNothing);
    expect(find.textContaining(dog.name), findsNothing);
    expect(t.widget<TextField>(textField('Peso (kg)')).readOnly, isFalse);
    expect(
      t.widget<TextField>(textField('Peso (kg)')).controller?.text,
      isEmpty,
    );
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'actual Cálculo rápido opens the registry without Hospitalización',
    (t) async {
      final raw = File('assets/clinical/catalog.v1.json').readAsStringSync();
      SharedPreferences.setMockInitialValues({'doses.catalog.v1': raw});
      final repo = FakeAuth()
        ..rows = [
          const ClinicMembership(
            clinicId: 'qa',
            clinicName: 'Clínica de pruebas',
            userId: 'user-a',
            role: ClinicRole.mvz,
          ),
        ];
      final auth = AuthViewModel(repo);
      await auth.start();
      final core = CoreViewModel(SettingsRepository(), const AppSettings());
      core.navigate('Cálculo rápido');
      final patients = RegistryRepository();
      await t.pumpWidget(
        VetDosisApp(model: core, auth: auth, patients: patients),
      );
      await t.pumpAndSettle();
      expect(find.text('Elegir paciente y peso registrado'), findsNothing);
      await tap(t, find.text('Elegir paciente del padrón'));
      expect(find.byType(RegistryDoseWeightPicker), findsOneWidget);
      await tap(t, find.text(dog.name));
      await tap(t, find.text('Confirmar este peso'));
      expect(find.byType(RegistryDoseWeightPicker), findsNothing);
      expect(find.text('Volver a peso manual'), findsOneWidget);
      expect(patients.scopes, [
        'roster:qa',
        'weight:qa/a',
        'one:qa/a',
        'weight:qa/a',
      ]);
      expect(patients.ownerReads, 0);
      expect(patients.eventReads, 0);
      expect(patients.writes, 0);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      core.dispose();
      auth.dispose();
      await repo.controller.close();
    },
  );
}
