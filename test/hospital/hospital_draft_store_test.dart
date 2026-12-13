import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_io.dart' show databaseFactoryIo;
import 'package:sembast/sembast_memory.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_cipher.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'package:vetdosis_pro/modules/offline/data/android_clinical_cipher.dart';
import 'package:vetdosis_pro/modules/hospital/data/hospital_draft_store.dart';

void main() {
  late HospitalDraftStore drafts;
  final member = ClinicMembership(
    userId: 'user-test',
    clinicId: 'clinic-test',
    role: ClinicRole.admin,
    clinicName: 'Clinica Test',
  );

  setUp(() async {
    final db = await databaseFactoryMemory.openDatabase(
      'draft-test-${DateTime.now().microsecondsSinceEpoch}',
    );
    addTearDown(db.close);
    final cipher = ClinicalCipher(SecretKey(List.filled(32, 7)));
    final store = ClinicalDraftStore(db, cipher: _TestCipher(cipher));
    drafts = HospitalDraftStore(store, member);
  });

  test('guarda y carga un borrador de cuidado', () async {
    final data = {
      'procedure': 'Fluidoterapia',
      'notes': 'Bolo 10 mL/kg',
      'medication': 'Lactato Ringer',
    };
    await drafts.save('pat-1', 'stay-1', 'care', data);

    final loaded = await drafts.load('pat-1', 'stay-1', 'care');
    expect(loaded, isNotNull);
    expect(loaded!['procedure'], 'Fluidoterapia');
    expect(loaded['notes'], 'Bolo 10 mL/kg');
    expect(loaded['medication'], 'Lactato Ringer');
  });

  test('recupera cuidados al reabrir el archivo local', () async {
    final directory = await Directory.systemTemp.createTemp('vetdosis-care-');
    addTearDown(() async {
      await directory.delete(recursive: true);
    });
    final filename = '${directory.path}/drafts.db';
    final key = SecretKey(List.filled(32, 7));

    HospitalDraftStore scopedDrafts(Database db) => HospitalDraftStore(
      ClinicalDraftStore(db, cipher: _TestCipher(ClinicalCipher(key))),
      member,
    );

    final first = await databaseFactoryIo.openDatabase(filename);
    try {
      await scopedDrafts(first).save('pat-test', 'stay-test', 'care', {
        'notes': 'Borrador ficticio sin enviar',
      });
    } finally {
      await first.close();
    }

    final reopened = await databaseFactoryIo.openDatabase(filename);
    try {
      final drafts = scopedDrafts(reopened);
      expect(await drafts.load('pat-test', 'stay-test', 'care'), {
        'notes': 'Borrador ficticio sin enviar',
      });
      expect(await drafts.load('pat-other', 'stay-test', 'care'), isNull);
    } finally {
      await reopened.close();
    }
  });

  test('load retorna null si no hay borrador', () async {
    final loaded = await drafts.load('pat-x', 'stay-x', 'care');
    expect(loaded, isNull);
  });

  test('remove elimina el borrador', () async {
    await drafts.save('pat-2', 'stay-2', 'discharge', {'reason': 'Alta'});
    expect(await drafts.load('pat-2', 'stay-2', 'discharge'), isNotNull);

    await drafts.remove('pat-2', 'stay-2', 'discharge');
    expect(await drafts.load('pat-2', 'stay-2', 'discharge'), isNull);
  });

  test('diferentes draftType no colisionan', () async {
    await drafts.save('pat-3', 'stay-3', 'care', {'a': 1});
    await drafts.save('pat-3', 'stay-3', 'discharge', {'b': 2});

    expect((await drafts.load('pat-3', 'stay-3', 'care'))!['a'], 1);
    expect((await drafts.load('pat-3', 'stay-3', 'discharge'))!['b'], 2);
  });

  test('diferentes pacientes no colisionan', () async {
    await drafts.save('pat-a', 'stay-a', 'care', {'x': 'A'});
    await drafts.save('pat-b', 'stay-b', 'care', {'x': 'B'});

    expect((await drafts.load('pat-a', 'stay-a', 'care'))!['x'], 'A');
    expect((await drafts.load('pat-b', 'stay-b', 'care'))!['x'], 'B');
  });

  test('el borrador sobrevive multiples guardados', () async {
    await drafts.save('pat-4', 'stay-4', 'weight', {'kg': '15.5'});
    await drafts.save('pat-4', 'stay-4', 'weight', {'kg': '16.0'});

    final loaded = await drafts.load('pat-4', 'stay-4', 'weight');
    expect(loaded!['kg'], '16.0');
  });
}

class _TestCipher extends AndroidClinicalCipher {
  final ClinicalCipher _real;
  _TestCipher(this._real);
  @override
  Future<String> seal(Map<String, Object?> payload, List<String> scope) =>
      _real.seal(payload, scope);
  @override
  Future<Map<String, Object?>> open(String envelope, List<String> scope) =>
      _real.open(envelope, scope);
}
