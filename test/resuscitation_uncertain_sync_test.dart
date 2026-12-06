import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/emergency_workspace.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'resuscitation_recovery_test.dart' show TestCipher;

class CleanupFailCipher extends TestCipher {
  bool failCleanup = false;
  @override
  Future<String> seal(Map<String, Object?> payload, List<String> scope) async {
    if (failCleanup &&
        payload['events'] is List &&
        (payload['events'] as List).isEmpty) {
      throw StateError('Synthetic local cleanup failure');
    }
    return super.seal(payload, scope);
  }
}

void main() {
  testWidgets(
    'remote confirmation survives local cleanup failure with truthful status',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = (await tester.runAsync(
        () => databaseFactoryMemory.openDatabase('cleanup-failure'),
      ))!;
      addTearDown(() => tester.runAsync(database.close));
      final cipher = CleanupFailCipher();
      final store = ClinicalDraftStore(database, cipher: cipher);
      const scope = ['author', 'clinic', 'patient', 'case', 'rcp-pending'];
      final operations = <String>[];
      Widget app() => MaterialApp(
        home: EmergencyWorkspace(
          patientName: 'Synthetic patient',
          species: 'Canino',
          draftStore: store,
          draftScope: scope,
          episodeId: 'episode',
          saveEvent: (event) async {
            operations.add(event['operation_id'] as String);
            cipher.failCleanup = operations.length == 1;
          },
        ),
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Registro de RCP'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reconocimiento del paro'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sincronizar pendientes'));
      await tester.pumpAndSettle();
      expect(operations, hasLength(1));
      expect(
        find.textContaining('Confirmado en el expediente'),
        findsOneWidget,
      );
      expect(
        find.textContaining('No se pudo actualizar el borrador local'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Sincronizado con el expediente. No quedan'),
        findsNothing,
      );
      final stale = await tester.runAsync(() => store.load(scope));
      expect(
        ((stale!['events'] as List).single as Map)['operation_id'],
        operations.single,
      );
      final retry = find.text('Reintentar guardado local');
      expect(retry, findsOneWidget);
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(operations, hasLength(1));
      expect(
        find.textContaining('Confirmado en el expediente'),
        findsOneWidget,
      );
      expect(
        find.textContaining('No se pudo actualizar el borrador local'),
        findsOneWidget,
      );
      expect(retry, findsOneWidget);
      cipher.failCleanup = false;
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(operations, hasLength(1));
      expect(retry, findsNothing);
      expect(
        find.textContaining('Sincronizado con el expediente. No quedan'),
        findsOneWidget,
      );
      expect(
        (await tester.runAsync(() => store.load(scope)))!['events'],
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      expect(find.textContaining('Pendientes: 0'), findsOneWidget);
      expect(operations, hasLength(1));
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'transient and uncertain RCP sync keep draft until explicit confirmation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = (await tester.runAsync(
        () => databaseFactoryMemory.openDatabase('rcp-uncertain-sync'),
      ))!;
      addTearDown(() => tester.runAsync(database.close));
      final store = ClinicalDraftStore(database, cipher: const TestCipher());
      const scope = ['author', 'clinic', 'patient', 'case', 'rcp-pending'];
      final attempts = <String>[];
      final payloads = <String>[];
      // Simulated receipt contract, not evidence of SQL/Supabase idempotence.
      final receipts = <String>{};
      Widget app(List<String> context) => MaterialApp(
        home: EmergencyWorkspace(
          patientName: 'Synthetic patient',
          species: 'Canino',
          draftStore: store,
          draftScope: context,
          episodeId: 'episode',
          saveEvent: (event) async {
            final operation = event['operation_id'] as String;
            attempts.add(operation);
            payloads.add(jsonEncode(event['fields']));
            if (attempts.length == 1) {
              throw StateError('Synthetic transient failure before receipt');
            }
            receipts.add(operation);
            if (attempts.length == 2) {
              throw TimeoutException(
                'Synthetic receipt accepted, acknowledgement lost',
              );
            }
          },
        ),
      );
      Future<void> reopen(List<String> context) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(app(context));
        await tester.pumpAndSettle();
      }

      Future<void> expectDurablePending(String operation) async {
        final snapshot = await tester.runAsync(() => store.load(scope));
        final row = (snapshot!['events'] as List).single as Map;
        expect(row['operation_id'], operation);
        expect(row['attempted'], isTrue);
        expect(find.textContaining('Pendientes: 1'), findsOneWidget);
      }

      await tester.pumpWidget(app(scope));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Registro de RCP'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reconocimiento del paro'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(attempts, isEmpty);

      await tester.tap(find.text('Sincronizar pendientes'));
      await tester.pumpAndSettle();
      expect(attempts, hasLength(1));
      expect(receipts, isEmpty);
      final operation = attempts.single;
      await expectDurablePending(operation);
      expect(find.textContaining('Guardado incompleto'), findsOneWidget);

      await reopen(scope);
      await expectDurablePending(operation);
      expect(
        attempts,
        hasLength(1),
      ); // Reopening must never send automatically.
      await tester.tap(find.text('Sincronizar pendientes'));
      await tester.pumpAndSettle();
      expect(attempts, hasLength(2));
      expect(receipts, {operation});
      await expectDurablePending(operation);
      expect(find.textContaining('Guardado incompleto'), findsOneWidget);

      await reopen([
        'author',
        'clinic',
        'patient',
        'other-case',
        'rcp-pending',
      ]);
      expect(find.textContaining('Pendientes: 0'), findsOneWidget);
      expect(attempts, hasLength(2));
      await reopen(scope);
      await expectDurablePending(operation);
      expect(attempts, hasLength(2));
      await tester.tap(find.text('Sincronizar pendientes'));
      await tester.pumpAndSettle();
      expect(attempts, [operation, operation, operation]);
      expect(payloads.toSet(), hasLength(1));
      expect(receipts, {operation});
      expect(find.textContaining('Pendientes: 0'), findsOneWidget);
      expect(
        find.textContaining('Sincronizado con el expediente. No quedan'),
        findsOneWidget,
      );
      final confirmed = await tester.runAsync(() => store.load(scope));
      expect(confirmed!['events'], isEmpty);

      await reopen(scope);
      expect(find.textContaining('Pendientes: 0'), findsOneWidget);
      expect(attempts, hasLength(3));
      final sync = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Sincronizar pendientes'),
      );
      expect(sync.onPressed, isNull);
      expect(
        await tester.runAsync(
          () => store.pendingResuscitations(scope[0], scope[1]),
        ),
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
