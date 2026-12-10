import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'package:vetdosis_pro/modules/offline/data/local_store.dart';
import 'package:vetdosis_pro/modules/offline/domain/offline_models.dart';
import 'package:vetdosis_pro/modules/operations/domain/operations_repository.dart';
import 'package:vetdosis_pro/modules/pending/data/pending_sources.dart';
import 'package:vetdosis_pro/modules/pending/domain/pending_entry.dart';
import 'resuscitation_recovery_test.dart' show TestCipher;

class Tasks implements OperationsRepository {
  final calls = <String>[];
  bool granted = true;
  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async {
    calls.add(clinic);
    return {
      'sections': {'tasks': granted},
      'tasks': [
        {'id': 't', 'title': 'Revisar registro', 'completed_at': null},
        {'id': 'done', 'title': 'Terminada', 'completed_at': '2026-12-10'},
      ],
    };
  }

  @override
  Future<void> write(String c, String a, Map<String, dynamic> d, String o) =>
      throw StateError('Must not write');
  @override
  Future<List<Map<String, dynamic>>> medical(
    String c, {
    Map<String, dynamic>? details,
    bool consent = false,
  }) => throw StateError('Must not read medical');
}

void main() {
  const scope = SyncScope('u', 'c');
  test(
    'queue projection preserves original states/IDs and ignores other scopes',
    () async {
      final db = await databaseFactoryMemory.openDatabase('pending-queue');
      addTearDown(db.close);
      final store = LocalStore(db);
      for (final state in QueueState.values) {
        final mutation = Mutation(
          id: state.name,
          scope: scope,
          kind: 'unknown',
          recordId: 'r-${state.name}',
          expectedVersion: 1,
          payload: {'private': 'never displayed'},
        );
        await store.enqueue(mutation);
        await store.update(QueueItem(mutation, state: state));
      }
      for (final other in [
        const SyncScope('u', 'other'),
        const SyncScope('other', 'c'),
      ]) {
        await store.enqueue(
          Mutation(
            id: 'hidden',
            scope: other,
            kind: 'x',
            recordId: 'x',
            expectedVersion: 0,
            payload: {},
          ),
        );
      }
      final source = pendingSources(
        scope: scope,
        allowed: (_) => false,
        sync: store,
      ).single;
      final rows = await source.load();
      expect(rows, hasLength(4));
      expect(rows.map((e) => e.state), [
        PendingState.queued,
        PendingState.queued,
        PendingState.conflict,
        PendingState.blocked,
      ]);
      expect(
        rows.every(
          (e) => e.route == null && !e.detail.contains('never displayed'),
        ),
        isTrue,
      );
      expect(await store.queue(scope), hasLength(4));
      expect((await source.load()).map((e) => e.id), rows.map((e) => e.id));
    },
  );

  test(
    'RCP classifies attempted events as uncertain and excludes cleared/foreign drafts',
    () async {
      final db = await databaseFactoryMemory.openDatabase('pending-rcp');
      addTearDown(db.close);
      final drafts = ClinicalDraftStore(db, cipher: const TestCipher());
      await drafts.save(
        ['u', 'c', 'p', 'case', 'rcp-pending'],
        {
          'episode_id': 'ep',
          'events': [
            {'operation_id': 'o1', 'attempted': false},
            {'operation_id': 'o2', 'attempted': true},
          ],
        },
      );
      await drafts.save(
        ['u', 'c', 'p', 'cleared', 'rcp-pending'],
        {'events': []},
      );
      await drafts.save(
        ['other', 'c', 'p', 'foreign', 'rcp-pending'],
        {
          'events': [
            {'operation_id': 'secret'},
          ],
        },
      );
      final source = pendingSources(
        scope: scope,
        allowed: (_) => true,
        drafts: drafts,
        clinicalAccess: true,
      ).single;
      final rows = await source.load();
      expect(rows.map((e) => e.state), [
        PendingState.local,
        PendingState.uncertain,
      ]);
      expect(
        rows.every(
          (e) =>
              e.patientId == 'p' && e.caseId == 'case' && e.episodeId == 'ep',
        ),
        isTrue,
      );
      expect(
        (await drafts.load(['u', 'c', 'p', 'case', 'rcp-pending']))!['events'],
        hasLength(2),
      );
      expect(
        pendingSources(scope: scope, allowed: (_) => true, drafts: drafts),
        isEmpty,
      );
      expect(
        pendingSources(
          scope: scope,
          allowed: (_) => false,
          drafts: drafts,
          clinicalAccess: true,
        ),
        isEmpty,
      );
    },
  );

  test(
    'register recovery uses original fixed scope and operation, not a new pending record',
    () async {
      final db = await databaseFactoryMemory.openDatabase('pending-register');
      addTearDown(db.close);
      final drafts = ClinicalDraftStore(db, cipher: const TestCipher());
      await drafts.save(
        ['u', 'c', 'clinic-register', 'rpbi', 'pending'],
        {'operation': 'same-operation', 'attempted': true},
      );
      final sources = pendingSources(
        scope: scope,
        allowed: (r) => r == 'Control de RPBI',
        drafts: drafts,
        clinicalAccess: true,
        clinicRegistersAvailable: true,
      );
      final row = (await sources.single.load()).single;
      expect(row.id, 'register:rpbi:same-operation');
      expect(row.state, PendingState.uncertain);
      expect(row.route, 'Control de RPBI');
      expect(
        pendingSources(
          scope: scope,
          allowed: (_) => true,
          drafts: drafts,
          clinicalAccess: false,
          clinicRegistersAvailable: true,
        ),
        isEmpty,
      );
    },
  );

  test(
    'tasks require section read access, use session clinic, exclude completed and never write',
    () async {
      final tasks = Tasks();
      final source = pendingSources(
        scope: scope,
        allowed: (_) => true,
        operations: tasks,
      ).single;
      expect((await source.load()).single.id, 'task:t');
      expect(tasks.calls, ['c']);
      tasks.granted = false;
      await expectLater(source.load(), throwsStateError);
      expect(
        pendingSources(scope: scope, allowed: (_) => false, operations: tasks),
        isEmpty,
      );
      final offline = pendingSources(
        scope: scope,
        allowed: (_) => true,
        operations: tasks,
        offline: true,
      ).single;
      await expectLater(offline.load(), throwsA(isA<NetworkUnavailable>()));
      expect(tasks.calls, ['c', 'c']);
    },
  );
}
