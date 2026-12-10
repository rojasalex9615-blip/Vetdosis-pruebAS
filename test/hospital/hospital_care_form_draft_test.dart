import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'package:vetdosis_pro/modules/offline/data/android_clinical_cipher.dart';
import 'package:vetdosis_pro/modules/hospital/data/hospital_draft_store.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_models.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_care.dart';
import 'package:vetdosis_pro/modules/hospital/presentation/hospital_care_form.dart';
import 'package:vetdosis_pro/modules/hospital/presentation/hospital_care_draft_controller.dart';

void main() {
  late HospitalDraftStore drafts;
  final member = ClinicMembership(
    userId: 'user-test',
    clinicId: 'clinic-test',
    role: ClinicRole.admin,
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
    final db = await databaseFactoryMemory.openDatabase(
      'test-${DateTime.now().microsecondsSinceEpoch}',
    );
    final store = ClinicalDraftStore(db, cipher: _SyncCipher());
    drafts = HospitalDraftStore(store, member);
  });

  // Widget test: form renders correctly without a draft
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

  // Unit tests: controller load/save/clear lifecycle
  test('controller.load retorna null si no hay borrador', () async {
    final controller = HospitalCareDraftController(
      store: drafts,
      stay: stay,
      draftType: 'care-feeding',
    );
    final data = await controller.load();
    expect(data, isNull);
    expect(controller.restored, false);
  });

  test('controller.load restaura datos y marca restored=true', () async {
    await drafts.save('pat-1', 'stay-1', 'care-feeding', {
      'food': 'Croquetas',
      'instructions': 'Dar cada 8 horas',
      'procedure': 'proc-1',
    });

    final controller = HospitalCareDraftController(
      store: drafts,
      stay: stay,
      draftType: 'care-feeding',
    );
    final data = await controller.load();
    expect(data, isNotNull);
    expect(data!['food'], 'Croquetas');
    expect(controller.restored, true);
  });

  test('controller.clear elimina el borrador tras envio exitoso', () async {
    await drafts.save('pat-1', 'stay-1', 'care-catheterReview', {
      'device': 'Catéter',
      'instructions': 'Revisar permeabilidad',
    });

    final controller = HospitalCareDraftController(
      store: drafts,
      stay: stay,
      draftType: 'care-catheterReview',
    );

    expect(await drafts.load('pat-1', 'stay-1', 'care-catheterReview'), isNotNull);

    await controller.clear();

    expect(await drafts.load('pat-1', 'stay-1', 'care-catheterReview'), isNull);
  });

  test('controller.load con store=null retorna null sin error', () async {
    final controller = HospitalCareDraftController(
      store: null,
      stay: stay,
      draftType: 'care-feeding',
    );
    final data = await controller.load();
    expect(data, isNull);
    expect(controller.restored, false);
  });
}

/// Cipher sincrono para tests: cifra con JSON (sin AES-GCM real).
/// Evita que las operaciones async de cryptography cuelguen los widget tests.
class _SyncCipher extends AndroidClinicalCipher {
  @override
  Future<String> seal(Map<String, Object?> payload, List<String> scope) async =>
      jsonEncode(payload);
  @override
  Future<Map<String, Object?>> open(String envelope, List<String> scope) async =>
      Map<String, Object?>.from(jsonDecode(envelope) as Map);
}
