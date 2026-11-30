import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_io.dart';
import 'package:cryptography/cryptography.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_cipher.dart';
import 'package:vetdosis_pro/modules/offline/data/android_clinical_cipher.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';

class TestCipher extends AndroidClinicalCipher {
  TestCipher(this.delegate);
  final ClinicalCipher delegate;
  @override
  Future<String> seal(Map<String, Object?> payload, List<String> scope) =>
      delegate.seal(payload, scope);
  @override
  Future<Map<String, Object?>> open(String envelope, List<String> scope) =>
      delegate.open(envelope, scope);
}

void main() {
  test('draft survives database reopen and is scoped and removable', () async {
    final directory = await Directory.systemTemp.createTemp('vetdosis-draft-test');
    addTearDown(() => directory.delete(recursive: true));
    final path = '${directory.path}/draft.db';
    final cipher = TestCipher(ClinicalCipher(await AesGcm.with256bits().newSecretKey()));
    const scope = ['user', 'clinic', 'patient', 'case', 'episode'];
    const payload = {'notes': 'Synthetic secret clinical draft', 'operation': 'stable-id'};
    var db = await databaseFactoryIo.openDatabase(path);
    await ClinicalDraftStore(db, cipher: cipher).save(scope, payload);
    await db.close();
    expect(await File(path).readAsString(), isNot(contains(payload['notes']!)));
    db = await databaseFactoryIo.openDatabase(path);
    try {
      final store = ClinicalDraftStore(db, cipher: cipher);
      expect(await store.load(scope), payload);
      expect(await store.load(['other', ...scope.skip(1)]), isNull);
      await store.remove(scope);
      expect(await store.load(scope), isNull);
    } finally {
      await db.close();
    }
  });
}
