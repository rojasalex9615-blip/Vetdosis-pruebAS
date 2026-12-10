import 'dart:async';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/hospital/data/hospital_draft_store.dart';
import 'package:vetdosis_pro/modules/hospital/presentation/hospital_care_draft_controller.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'package:vetdosis_pro/modules/offline/domain/offline_models.dart';
import 'package:vetdosis_pro/modules/pending/data/pending_sources.dart';
import 'package:vetdosis_pro/modules/pending/domain/pending_entry.dart';
import '../resuscitation_recovery_test.dart' show TestCipher;
import '../hospital_test.dart' show stay;
import 'hospital_pending_test_support.dart';

void main() {
  late Database db;
  late ClinicalDraftStore encrypted;
  late ControlledHospitalStore store;
  var sequence = 0;
  setUp(() async {
    db = await databaseFactoryMemory.openDatabase(
      'hospital-pending-${sequence++}',
    );
    encrypted = ClinicalDraftStore(db, cipher: const TestCipher());
    store = ControlledHospitalStore(encrypted);
  });
  tearDown(() => db.close());

  test(
    'projection scopes user/clinic/stay/type and excludes confirmed receipts',
    () async {
      await store.save('p1', 's1', 'care-feeding', {
        'operation': 'o1',
        'attempted': false,
      });
      await store.save('p1', 's2', 'care-catheterReview', {
        'operation': 'o2',
        'attempted': true,
      });
      await store.save('p1', 's1', 'discharge', {'legacy': true});
      await store.save('p1', 's3', 'weight', {'confirmed': true});
      for (final foreign in [
        const ClinicMembership(
          userId: 'other',
          clinicId: 'a',
          clinicName: 'X',
          role: ClinicRole.admin,
        ),
        const ClinicMembership(
          userId: 'user-a',
          clinicId: 'other',
          clinicName: 'X',
          role: ClinicRole.admin,
        ),
      ]) {
        await HospitalDraftStore(
          encrypted,
          foreign,
        ).save('secret', 'hidden', 'care-feeding', {'operation': 'private'});
      }
      final sources = pendingSources(
        scope: const SyncScope('user-a', 'a'),
        allowed: (_) => true,
        clinicalAccess: true,
        hospitalDrafts: store,
      );
      final rows = await sources.single.load();
      expect(rows.map((r) => r.state), [
        PendingState.local,
        PendingState.uncertain,
        PendingState.blocked,
      ]);
      expect(rows.map((r) => r.stayId), ['s1', 's2', 's1']);
      expect(
        rows.every((r) => r.patientId == 'p1' && r.route == 'Hospitalización'),
        isTrue,
      );
      expect(
        pendingSources(
          scope: const SyncScope('user-a', 'a'),
          allowed: (_) => true,
          hospitalDrafts: store,
        ),
        isEmpty,
      );
      expect(
        pendingSources(
          scope: const SyncScope('user-a', 'a'),
          allowed: (_) => false,
          clinicalAccess: true,
          hospitalDrafts: store,
        ),
        isEmpty,
      );
      final mismatched = pendingSources(
        scope: const SyncScope('other', 'a'),
        allowed: (_) => true,
        clinicalAccess: true,
        hospitalDrafts: store,
      );
      await expectLater(mismatched.single.load(), throwsStateError);
      await store.remove('p1', 's1', 'care-feeding');
      expect(
        (await sources.single.load()).map((r) => r.id),
        isNot(contains(rows.first.id)),
      );
      expect(await store.load('p1', 's1', 'discharge'), isNotNull);
    },
  );

  test(
    'legacy known scope backfills existing encrypted index, never another payload store',
    () async {
      const scope = ['user-a', 'a', 'p', 'stay', 'care-feeding'];
      final key = sha256.convert(utf8.encode(jsonEncode(scope))).toString();
      await StoreRef<String, String>('clinical-drafts-encrypted-v1')
          .record(key)
          .put(db, await encrypted.cipher.seal({'food': 'legacy'}, scope));
      expect(await store.pending(), isEmpty);
      expect(
        (await store.load('p', 'stay', 'care-feeding'))!['food'],
        'legacy',
      );
      expect((await store.pending()).single['stay_id'], 'stay');
      await store.remove('p', 'stay', 'care-feeding');
      expect(await store.pending(), isEmpty);
      expect(
        await encrypted.load(['user-a', 'a', 'hospital', 'index', 'v1']),
        isNull,
      );
    },
  );

  test('concurrent independent stays keep all indexed scopes', () async {
    await Future.wait([
      for (var i = 1; i <= 3; i++)
        store.save('patient-$i', 'stay-$i', 'care-feeding', {
          'operation': 'o$i',
        }),
    ]);
    expect((await store.pending()).map((row) => row['stay_id']).toSet(), {
      'stay-1',
      'stay-2',
      'stay-3',
    });
    expect(
      () => store.save('hospital', 'index', 'v1', {}),
      throwsArgumentError,
    );
    expect(() => store.load('p', 's', 'rcp-pending'), throwsArgumentError);
  });

  test('malformed index cannot cross user/clinic boundaries', () async {
    await encrypted.save(
      ['user-a', 'a', 'hospital', 'index', 'v1'],
      {
        'scopes': [
          ['other', 'a', 'p', 'stay', 'care-feeding'],
        ],
      },
    );
    await expectLater(store.pending(), throwsFormatException);
  });

  test(
    'serialized writes finish before receipt and removal; no draft resurrection',
    () async {
      final controller = HospitalCareDraftController(
        store: store,
        stay: stay(),
        draftType: 'care-feeding',
      );
      store.gate = Completer<void>();
      final first = controller.persistNow({'version': 1});
      final second = controller.persistNow({'version': 2});
      final confirmed = controller.confirm({'operation': 'same'});
      store.gate!.complete();
      await Future.wait([first, second, confirmed]);
      controller.dispose();
      expect(store.trace, [
        'start:1',
        'saved:1',
        'start:2',
        'saved:2',
        'start:true',
        'saved:true',
        'remove',
      ]);
      expect(await store.pending(), isEmpty);
      expect(await store.load('patient-a', 'stay-a', 'care-feeding'), isNull);
    },
  );

  test(
    'dispose captures last immutable edit without reading destroyed controllers',
    () async {
      final controller = HospitalCareDraftController(
        store: store,
        stay: stay(),
        draftType: 'care-feeding',
      );
      final values = <String, Object?>{
        'minutes': [600],
        'food': 'last edit',
      };
      controller.scheduleSave(() => values);
      (values['minutes'] as List).add(700);
      values['food'] = 'changed later';
      controller.dispose();
      await controller.flush();
      final saved = await store.load('patient-a', 'stay-a', 'care-feeding');
      expect(saved!['food'], 'last edit');
      expect(saved['minutes'], [600]);
    },
  );

  test(
    'confirmation receipt hides a confirmed draft even if physical cleanup fails',
    () async {
      final controller = HospitalCareDraftController(
        store: store,
        stay: stay(),
        draftType: 'care-feeding',
      );
      await controller.persistNow({'operation': 'same', 'attempted': true});
      store.failRemove = true;
      await expectLater(
        controller.confirm({'operation': 'same'}),
        throwsStateError,
      );
      expect(await store.pending(), isEmpty);
      expect(
        (await store.load('patient-a', 'stay-a', 'care-feeding'))!['confirmed'],
        isTrue,
      );
      store.failRemove = false;
      await controller.confirm({'operation': 'same'});
      expect(await store.load('patient-a', 'stay-a', 'care-feeding'), isNull);
      controller.dispose();
    },
  );

  test(
    'lost context cannot write a queued snapshot or restore private data',
    () async {
      var current = true;
      final controller = HospitalCareDraftController(
        store: store,
        stay: stay(),
        draftType: 'care-feeding',
        isCurrent: () => current,
      );
      final pending = controller.persistNow({'private': 'synthetic'});
      current = false;
      await expectLater(pending, throwsStateError);
      await expectLater(controller.load(), throwsStateError);
      expect(store.trace, isEmpty);
      controller.dispose();
    },
  );
}
