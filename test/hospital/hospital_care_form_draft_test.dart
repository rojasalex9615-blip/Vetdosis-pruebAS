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
        save: (_, _, _, _, _) async => true,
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

  // === Tests de concurrencia (QA de GPT-6.2, PR #250) ===

  test('dispose dispara save pendiente en lugar de perderlo', () async {
    final controller = HospitalCareDraftController(
      store: drafts,
      stay: stay,
      draftType: 'care-feeding',
    );
    controller.scheduleSave(() => {'food': 'Croquetas frescas'});
    // No esperamos los 2s del debounce: el usuario cierra antes.
    controller.dispose();
    // dispose() es sincrono pero el save queda en vuelo (fire-and-forget).
    // Damos tiempo a que complete.
    await Future.delayed(const Duration(milliseconds: 200));
    final data = await drafts.load('pat-1', 'stay-1', 'care-feeding');
    expect(data, isNotNull, reason: 'dispose debio disparar el save pendiente');
    expect(data!['food'], 'Croquetas frescas');
  });

  test('dispose sin debounce pendiente no falla y no guarda nada', () async {
    final controller = HospitalCareDraftController(
      store: drafts,
      stay: stay,
      draftType: 'care-feeding',
    );
    controller.dispose();
    final data = await drafts.load('pat-1', 'stay-1', 'care-feeding');
    expect(data, isNull);
  });

  test('clear espera save en vuelo; no recrea borrador tras envio', () async {
    // Store con save lento para forzar la carrera: el save tarda 300ms,
    // asi que cuando clear() se llama justo despues de que el timer
    // dispara, el save sigue en vuelo.
    final slowStore = _DelayedHospitalDraftStore(
      drafts, const Duration(milliseconds: 300));
    final controller = HospitalCareDraftController(
      store: slowStore,
      stay: stay,
      draftType: 'care-feeding',
    );
    controller.scheduleSave(() => {'food': 'Croquetas'});
    // Esperamos a que el timer de 2s dispare el save (que tardara 300ms).
    await Future.delayed(const Duration(seconds: 2, milliseconds: 50));
    // En este punto el save esta en vuelo (le quedan ~250ms).
    // Llamamos clear() sin esperar a que el save termine por si solo.
    await controller.clear();
    // clear() debe haber esperado al save en vuelo antes de remove().
    // Si no lo esperara, el save completaria despues del remove y
    // recrearia el borrador fantasma.
    final data = await drafts.load('pat-1', 'stay-1', 'care-feeding');
    expect(data, isNull, reason: 'clear debio esperar el save en vuelo antes de eliminar');
  });

  test('clear sin save en vuelo elimina normalmente', () async {
    await drafts.save('pat-1', 'stay-1', 'care-feeding', {'food': 'x'});
    final controller = HospitalCareDraftController(
      store: drafts,
      stay: stay,
      draftType: 'care-feeding',
    );
    await controller.clear();
    expect(await drafts.load('pat-1', 'stay-1', 'care-feeding'), isNull);
  });

  test('scheduleSave reemplaza debounce anterior sin disparar save doble', () async {
    final controller = HospitalCareDraftController(
      store: drafts,
      stay: stay,
      draftType: 'care-feeding',
    );
    // Programa dos saves seguidos: solo el ultimo debe ejecutarse.
    controller.scheduleSave(() => {'food': 'primero'});
    controller.scheduleSave(() => {'food': 'segundo'});
    // Esperamos a que el debounce del segundo dispare.
    await Future.delayed(const Duration(seconds: 2, milliseconds: 200));
    final data = await drafts.load('pat-1', 'stay-1', 'care-feeding');
    expect(data, isNotNull);
    expect(data!['food'], 'segundo', reason: 'el primer debounce fue cancelado');
    controller.dispose();
  });

  // === Test de restauracion tardia frente a edicion (QA GPT-6.2) ===

  testWidgets('restauracion tardia no sobrescribe edits del usuario', (tester) async {
    // Guardar un borrador con food viejo que NO debe sobrescribir.
    await drafts.save('pat-1', 'stay-1', 'care-feeding', {'food': 'Comida vieja'});

    // Store con load retardado: simula cipher+Sembast lento.
    final slowLoad = _DelayedLoadHospitalDraftStore(drafts, const Duration(milliseconds: 300));

    await tester.pumpWidget(MaterialApp(
      home: HospitalCareForm(
        stay: stay,
        kind: HospitalCareKind.feeding,
        reviewTypes: const [HospitalReviewType('proc-1', 'Alimentación')],
        save: (_, _, _, _, _) async => true,
        draftStore: slowLoad,
        member: member,
      ),
    ));

    // Pump inicial: el formulario se construye, _tryRestoreDraft dispara load (300ms).
    await tester.pump();

    // El usuario escribe ANTES de que load complete.
    await tester.enterText(find.byType(TextField).at(0), 'Comida nueva');

    // Avanzar el reloj para que load complete.
    await tester.pump(const Duration(milliseconds: 400));

    // El food field debe tener lo que el usuario escribio, no el borrador.
    final foodField = tester.widget<TextField>(find.byType(TextField).at(0));
    expect(foodField.controller?.text, 'Comida nueva',
        reason: 'restore tardio no debe sobrescribir lo que el usuario ya escribio');
    expect(find.text('Comida vieja'), findsNothing);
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

/// Store con save retardado para forzar carreras save/clear observables.
class _DelayedHospitalDraftStore extends HospitalDraftStore {
  _DelayedHospitalDraftStore(super.inner, super.member, this.saveDelay);

  final Duration saveDelay;

  @override
  Future<void> save(
      String patientId, String stayId, String draftType, Map<String, Object?> data) async {
    await Future.delayed(saveDelay);
    await super.save(patientId, stayId, draftType, data);
  }
}

/// Store con load retardado para simular restore tardio frente a edicion.
class _DelayedLoadHospitalDraftStore extends HospitalDraftStore {
  _DelayedLoadHospitalDraftStore(super.inner, super.member, this.loadDelay);

  final Duration loadDelay;

  @override
  Future<Map<String, Object?>?> load(
      String patientId, String stayId, String draftType) async {
    await Future.delayed(loadDelay);
    return await super.load(patientId, stayId, draftType);
  }
}
