import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/emergency_workspace.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'resuscitation_recovery_test.dart' show TestCipher;

void main() {
  testWidgets('typed RCP note survives recreation only in its original scope', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = (await tester.runAsync(
      () => databaseFactoryMemory.openDatabase('rcp-note-scopes'),
    ))!;
    addTearDown(() => tester.runAsync(database.close));
    // This cipher is a test double. Native Keystore has separate emulator QA.
    final store = ClinicalDraftStore(database, cipher: const TestCipher());
    const original = ['author', 'clinic', 'patient', 'case', 'rcp-pending'];
    var remoteWrites = 0;
    String? remoteOperation;
    Widget app(List<String> scope) => MaterialApp(
      home: EmergencyWorkspace(
        patientName: 'Synthetic patient',
        species: 'Canino',
        draftStore: store,
        draftScope: scope,
        episodeId: 'synthetic-episode',
        saveEvent: (event) async {
          remoteOperation = event['operation_id'] as String;
          remoteWrites++;
        },
      ),
    );
    await tester.pumpWidget(app(original));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registro de RCP'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Synthetic scoped note');
    await tester.tap(find.text('Guardar borrador local'));
    await tester.pumpAndSettle();
    expect(find.text('Borrador cifrado guardado'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    final snapshot = await tester.runAsync(() => store.load(original));
    final saved = (snapshot!['events'] as List).single as Map;
    final operation = saved['operation_id'];
    expect(operation, isA<String>());
    expect((operation as String).isNotEmpty, isTrue);
    expect((saved['fields'] as Map)['notes'], 'Synthetic scoped note');
    expect((saved['fields'] as Map)['author_id'], original.first);
    expect(remoteWrites, 0);

    for (var index = 0; index < 4; index++) {
      final changed = [...original];
      changed[index] = 'other-${original[index]}';
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app(changed));
      await tester.pumpAndSettle();
      expect(find.textContaining('Pendientes: 0'), findsOneWidget);
      await tester.tap(find.text('Registro de RCP'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Synthetic scoped note'), findsNothing);
      // Exit the empty context normally; it must not overwrite the original.
      await tester.pageBack();
      await tester.pumpAndSettle();
      final preserved = await tester.runAsync(() => store.load(original));
      expect(
        ((preserved!['events'] as List).single as Map)['operation_id'],
        operation,
      );
    }

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(original));
    await tester.pumpAndSettle();
    expect(find.text('Borrador cifrado recuperado'), findsOneWidget);
    expect(find.textContaining('Pendientes: 1'), findsOneWidget);
    await tester.tap(find.text('Registro de RCP'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Synthetic scoped note'), findsOneWidget);
    expect(remoteWrites, 0);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sincronizar pendientes'));
    await tester.pumpAndSettle();
    expect(remoteWrites, 1);
    expect(remoteOperation, operation);
    expect(
      (await tester.runAsync(() => store.load(original)))!['events'],
      isEmpty,
    );
    // A confirmed note must not reappear as pending on the next opening.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(original));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pendientes: 0'), findsOneWidget);
    expect(remoteWrites, 1);
    expect(
      await tester.runAsync(
        () => store.pendingResuscitations(original[0], original[1]),
      ),
      isEmpty,
    );
    await tester.pumpWidget(const SizedBox());
  });
}
