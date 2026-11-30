import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sembast/sembast.dart';
import 'android_clinical_cipher.dart';

class ClinicalDraftStore {
  ClinicalDraftStore(this.database, {this.cipher = const AndroidClinicalCipher()});
  final Database database;
  final AndroidClinicalCipher cipher;
  final _store = StoreRef<String, String>('clinical-drafts-encrypted-v1');

  String _key(List<String> scope) {
    if (scope.length != 5 || scope.any((value) => value.trim().isEmpty)) {
      throw ArgumentError('Invalid clinical draft scope');
    }
    return sha256.convert(utf8.encode(jsonEncode(scope))).toString();
  }

  Future<void> save(List<String> scope, Map<String, Object?> snapshot) async {
    final id = _key(scope);
    final envelope = await cipher.seal(snapshot, scope);
    await _store.record(id).put(database, envelope);
  }

  Future<Map<String, Object?>?> load(List<String> scope) async {
    final envelope = await _store.record(_key(scope)).get(database);
    if (envelope == null) return null;
    return cipher.open(envelope, scope);
  }

  Future<void> remove(List<String> scope) async {
    await _store.record(_key(scope)).delete(database);
  }
}
