import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/offline/data/local_store.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'package:vetdosis_pro/modules/offline/data/android_clinical_cipher.dart';
import 'package:vetdosis_pro/modules/offline/domain/offline_models.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/resuscitation_recovery_screen.dart';
import 'support/fake_auth.dart';

class RecoveryCipher extends AndroidClinicalCipher {
  const RecoveryCipher();
  @override
  Future<String> seal(Map<String, Object?> payload, List<String> scope) async =>
      jsonEncode({'scope':scope, 'payload':payload});
  @override
  Future<Map<String, Object?>> open(String envelope, List<String> scope) async {
    final row = jsonDecode(envelope) as Map;
    if (jsonEncode(row['scope']) != jsonEncode(scope)) throw StateError('Scope');
    return Map<String, Object?>.from(row['payload'] as Map);
  }
}

class FailingIndexCipher extends RecoveryCipher {
  @override
  Future<String> seal(Map<String, Object?> payload, List<String> scope) {
    if (scope.last == 'v1') throw StateError('Index unavailable');
    return super.seal(payload, scope);
  }
}

void main() {
  test('index failure rolls back draft and concurrent saves preserve both scopes', () async {
    final db = await databaseFactoryMemory.openDatabase('atomic-index');
    addTearDown(db.close);
    final failing = ClinicalDraftStore(db, cipher: FailingIndexCipher());
    const first = ['user', 'clinic', 'patient1', 'case1', 'rcp-pending'];
    const second = ['user', 'clinic', 'patient2', 'case2', 'rcp-pending'];
    final snapshot = <String, Object?>{'episode_id':'episode', 'events':[{}]};
    await expectLater(failing.save(first, snapshot), throwsStateError);
    expect(await failing.load(first), isNull);
    final store = ClinicalDraftStore(db, cipher: const RecoveryCipher());
    await Future.wait([store.save(first, snapshot), store.save(second, snapshot)]);
    expect(await store.pendingResuscitations('user', 'clinic'), hasLength(2));
  });

  testWidgets('offline index survives reopening, isolates clinics and locks at expiry',
      (tester) async {
    var now = DateTime.utc(2026, 12, 6);
    final db = (await tester.runAsync(() =>
        databaseFactoryMemory.openDatabase('recovery-index')))!;
    final cache = LocalStore(db);
    final store = ClinicalDraftStore(db, cipher: const RecoveryCipher());
    final repo = FakeAuth();
    final auth = AuthViewModel(repo, cache: cache, now: () => now);
    auth.active = member;
    auth.offline = true;
    await tester.runAsync(() async {
      await cache.writeAccess(MembershipSnapshot(member.userId, [member], now));
      await store.save(['user-a','a','patient','case','rcp-pending'], {
        'episode_id':'episode',
        'events':[{'fields':{'label':'Evento sintético','observed_at':'UTC','notes':'Nota local'}}],
      });
      expect(await store.pendingResuscitations('user-a','other'), isEmpty);
      expect(await store.pendingResuscitations('other','a'), isEmpty);
      final restored = ClinicalDraftStore(db, cipher: const RecoveryCipher());
      expect(await restored.pendingResuscitations('user-a','a'), hasLength(1));
    });
    await tester.pumpWidget(MaterialApp(home:
        ResuscitationRecoveryScreen(auth:auth, store:store)));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.text('Evento sintético'), findsOneWidget);
    expect(find.text('Guardar pendientes'), findsNothing);
    now = now.add(const Duration(hours:24));
    await tester.pump(const Duration(hours:24));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds:50));
    });
    await tester.pumpAndSettle();
    expect(find.text('Evento sintético'), findsNothing);
    expect(find.textContaining('No se pudo verificar'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
    await repo.controller.close();
    await tester.runAsync(db.close);
  });
}
