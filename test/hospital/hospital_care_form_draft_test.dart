import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_cipher.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'package:vetdosis_pro/modules/offline/data/android_clinical_cipher.dart';
import 'package:vetdosis_pro/modules/hospital/data/hospital_draft_store.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_models.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_care.dart';
import 'package:vetdosis_pro/modules/hospital/presentation/hospital_care_form.dart';

void main() {
  late HospitalDraftStore drafts;
  final member = ClinicMembership(
    userId: 'user-test',
    clinicId: 'clinic-test',
    role: ClinicRole.admin,
    displayName: 'Test',
    clinicName: 'Clinica Test',
  );
  final stay = HospitalStay(
    id: 'stay-1',
    clinicId: 'clinic-test',
    patientId: 'pat-1',
    patientName: 'Firulais',
    species: 'Canino',
    cage: 'A-1',
    admittedAt: DateTime(2026, 12, 1),
    version: 1,
  );

  setUp(() async {
    final db = await databaseFactoryMemory.createDatabase();
    final cipher = ClinicalCipher(_TestKey());
    final store = ClinicalDraftStore(db, cipher: _TestCipher(cipher));
    drafts = HospitalDraftStore(store, member);
  });

  testWidgets('formulario abre sin borrador previo', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: HospitalCareForm(
        stay: stay,
        kind: HospitalCareKind.feeding,
        reviewTypes: const [HospitalReviewType('proc-1', 'Alimentación')],
        save: (_, __, ___, ____, _____) async => true,
        draftStore: drafts,
        member: member,
      ),
    ));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(find.text('Firulais · Jaula A-1'), findsOneWidget);
    expect(find.byIcon(Icons.restore), findsNothing);
  });

  testWidgets('guarda borrador al editar y lo recupera al reabrir', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: HospitalCareForm(
        stay: stay,
        kind: HospitalCareKind.feeding,
        reviewTypes: const [HospitalReviewType('proc-1', 'Alimentación')],
        save: (_, __, ___, ____, _____) async => true,
        draftStore: drafts,
        member: member,
      ),
    ));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    
    await tester.enterText(find.byType(TextField).at(0), 'Croquetas');
    await tester.pumpAndSettle(const Duration(seconds: 3));
    
    final loaded = await drafts.load('pat-1', 'stay-1', 'care-feeding');
    expect(loaded, isNotNull);
    expect(loaded!['food'], 'Croquetas');
  });

  testWidgets('muestra aviso de borrador recuperado', (tester) async {
    await drafts.save('pat-1', 'stay-1', 'care-feeding', {
      'food': 'Dieta casera',
      'instructions': 'Dar cada 8 horas',
      'procedure': 'proc-1',
      'minutes': [480, 960],
    });

    await tester.pumpWidget(MaterialApp(
      home: HospitalCareForm(
        stay: stay,
        kind: HospitalCareKind.feeding,
        reviewTypes: const [HospitalReviewType('proc-1', 'Alimentación')],
        save: (_, __, ___, ____, _____) async => true,
        draftStore: drafts,
        member: member,
      ),
    ));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    
    expect(find.byIcon(Icons.restore), findsOneWidget);
    expect(find.textContaining('borrador sin guardar'), findsOneWidget);
  });

  testWidgets('limpia el borrador tras guardar exitosamente', (tester) async {
    await drafts.save('pat-1', 'stay-1', 'care-checks', {
      'device': 'Catéter',
      'instructions': 'Revisar permeabilidad',
      'procedure': 'proc-2',
      'delay': '30',
    });

    await tester.pumpWidget(MaterialApp(
      home: HospitalCareForm(
        stay: stay,
        kind: HospitalCareKind.checks,
        reviewTypes: const [HospitalReviewType('proc-2', 'Revisión')],
        save: (_, __, ___, ____, _____) async => true,
        draftStore: drafts,
        member: member,
      ),
    ));
    await tester.pumpAndSettle(const Duration(seconds: 2));

    final checkbox = find.byType(CheckboxListTile);
    expect(checkbox, findsOneWidget);
    await tester.tap(checkbox);
    await tester.pump();

    final saveButton = find.byType(FilledButton);
    await tester.tap(saveButton);
    await tester.pumpAndSettle(const Duration(seconds: 3));

    final remaining = await drafts.load('pat-1', 'stay-1', 'care-checks');
    expect(remaining, isNull);
  });
}

class _TestKey implements SecretKey {
  final List<int> _bytes;
  _TestKey() : _bytes = List.filled(32, 7);
  @override
  List<int> extractBytes() => _bytes;
  @override
  Future<List<int>> extract() async => _bytes;
}

class _TestCipher extends AndroidClinicalCipher {
  final ClinicalCipher _real;
  _TestCipher(this._real) : super(const _StubKey());
  @override
  Future<String> seal(Map<String, Object?> payload, List<String> scope) =>
      _real.seal(payload, scope);
  @override
  Future<Map<String, Object?>> open(String envelope, List<String> scope) =>
      _real.open(envelope, scope);
}

class _StubKey implements SecretKey {
  const _StubKey();
  @override
  List<int> extractBytes() => [];
  @override
  Future<List<int>> extract() async => [];
}
