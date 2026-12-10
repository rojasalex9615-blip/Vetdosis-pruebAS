import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:sembast/sembast.dart';
import 'android_clinical_cipher.dart';

class ClinicalDraftStore {
  ClinicalDraftStore(
    this.database, {
    this.cipher = const AndroidClinicalCipher(),
  });
  final Database database;
  final AndroidClinicalCipher cipher;
  final _store = StoreRef<String, String>('clinical-drafts-encrypted-v1');

  // Existing hospital draft types; scopes and payloads keep their original keys.
  static const hospitalDraftTypes = {
    'care',
    'care-feeding',
    'care-catheterReview',
    'care-equipmentChange',
    'discharge',
    'weight',
  };
  String? _family(List<String> scope) => scope.last == 'rcp-pending'
      ? 'rcp'
      : hospitalDraftTypes.contains(scope.last)
      ? 'hospital'
      : null;

  String _key(List<String> scope) {
    if (scope.length != 5 || scope.any((value) => value.trim().isEmpty)) {
      throw ArgumentError('Invalid clinical draft scope');
    }
    return sha256.convert(utf8.encode(jsonEncode(scope))).toString();
  }

  Future<void> save(List<String> scope, Map<String, Object?> snapshot) async {
    final id = _key(scope);
    final envelope = await cipher.seal(snapshot, scope);
    await database.transaction((transaction) async {
      await _store.record(id).put(transaction, envelope);
      await _registerScope(transaction, scope);
    });
  }

  Future<void> _registerScope(
    DatabaseClient transaction,
    List<String> scope,
  ) async {
    final family = _family(scope);
    if (family == null) return;
    final indexScope = [scope[0], scope[1], family, 'index', 'v1'];
    final indexId = _key(indexScope);
    final previous = await _store.record(indexId).get(transaction);
    final index = previous == null
        ? <String, Object?>{}
        : await cipher.open(previous, indexScope);
    final scopes = (index['scopes'] as List? ?? [])
        .map((row) => List<String>.from(row as List))
        .toList();
    if (scopes.any((row) => jsonEncode(row) == jsonEncode(scope))) {
      return;
    }
    scopes.add(List<String>.of(scope));
    final sealed = await cipher.seal({'scopes': scopes}, indexScope);
    await _store.record(indexId).put(transaction, sealed);
  }

  Future<Map<String, Object?>?> load(List<String> scope) async {
    final envelope = await _store.record(_key(scope)).get(database);
    if (envelope == null) return null;
    final snapshot = await cipher.open(envelope, scope);
    if (_family(scope) != null) {
      // A known scope can backfill the encrypted index for older drafts.
      await database.transaction(
        (transaction) => _registerScope(transaction, scope),
      );
    }
    return snapshot;
  }

  Future<List<Map<String, Object?>>> pendingResuscitations(
    String userId,
    String clinicId,
  ) async {
    final indexScope = [userId, clinicId, 'rcp', 'index', 'v1'];
    final index = await load(indexScope);
    final results = <Map<String, Object?>>[];
    for (final row in index?['scopes'] as List? ?? []) {
      final scope = List<String>.from(row as List);
      if (scope.length != 5 ||
          scope[0] != userId ||
          scope[1] != clinicId ||
          scope.last != 'rcp-pending') {
        throw const FormatException('Invalid recovery index scope');
      }
      final snapshot = await load(scope);
      if (snapshot != null && (snapshot['events'] as List).isNotEmpty) {
        results.add({...snapshot, 'case_id': scope[3], 'patient_id': scope[2]});
      }
    }
    return results;
  }

  /// Enumerates only the original hospital scopes in the encrypted index.
  /// Does not copy payloads or create another queue. Older known scopes are
  /// backfilled by load(), just like RCP recovery.
  Future<List<Map<String, Object?>>> pendingHospitalDrafts(
    String userId,
    String clinicId,
  ) async {
    final index = await load([userId, clinicId, 'hospital', 'index', 'v1']);
    final results = <Map<String, Object?>>[];
    for (final row in index?['scopes'] as List? ?? []) {
      final scope = List<String>.from(row as List);
      if (scope.length != 5 ||
          scope[0] != userId ||
          scope[1] != clinicId ||
          !hospitalDraftTypes.contains(scope[4])) {
        throw const FormatException('Invalid hospital recovery scope');
      }
      final data = await load(scope);
      if (data != null && data['confirmed'] != true) {
        results.add({
          'patient_id': scope[2],
          'stay_id': scope[3],
          'draft_type': scope[4],
          'data': data,
        });
      }
    }
    return results;
  }

  Future<void> remove(List<String> scope) async {
    final id = _key(scope);
    await database.transaction((transaction) async {
      await _store.record(id).delete(transaction);
      if (_family(scope) != 'hospital') return;
      final indexScope = [scope[0], scope[1], 'hospital', 'index', 'v1'];
      final indexId = _key(indexScope);
      final envelope = await _store.record(indexId).get(transaction);
      if (envelope == null) return;
      final index = await cipher.open(envelope, indexScope);
      final scopes = (index['scopes'] as List)
          .where((row) => jsonEncode(row) != jsonEncode(scope))
          .toList();
      if (scopes.isEmpty) {
        await _store.record(indexId).delete(transaction);
      } else {
        await _store
            .record(indexId)
            .put(
              transaction,
              await cipher.seal({'scopes': scopes}, indexScope),
            );
      }
    });
  }
}
