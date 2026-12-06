import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'package:vetdosis_pro/modules/offline/data/android_clinical_cipher.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/emergency_workspace.dart';

class TestCipher extends AndroidClinicalCipher {
  const TestCipher();
  @override
  Future<String> seal(Map<String, Object?> payload, List<String> scope) async =>
      jsonEncode({'scope': scope, 'payload': payload});
  @override
  Future<Map<String, Object?>> open(String envelope, List<String> scope) async {
    final row = jsonDecode(envelope) as Map;
    if (jsonEncode(row['scope']) != jsonEncode(scope)) throw StateError('Scope');
    return Map<String, Object?>.from(row['payload'] as Map);
  }
}

void main() {
  testWidgets('recreated workspace restores pending RCP and retries stable identity',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final database = (await tester.runAsync(() => databaseFactoryMemory.openDatabase('rcp')))!;
    addTearDown(() => tester.runAsync(database.close));
    final store = ClinicalDraftStore(database, cipher: const TestCipher());
    const scope = ['author', 'clinic', 'patient', 'case', 'rcp-pending'];
    final attempts = <String>[];
    Widget app() => MaterialApp(home: EmergencyWorkspace(
      patientName: 'Sintético', species: 'Canino', draftStore: store,
      draftScope: scope, episodeId: 'episode',
      saveEvent: (event) async {
        attempts.add(event['operation_id'] as String);
        if (attempts.length == 1) throw StateError('Network');
      },
    ));
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registro de RCP'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Iniciar o continuar cronómetro'));
    await tester.pump();
    await tester.tap(find.text('Reconocimiento del paro'));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sincronizar pendientes'));
    await tester.pumpAndSettle();
    final snapshot = await tester.runAsync(() => store.load(scope));
    expect(snapshot!['events'], hasLength(1));
    expect(snapshot['clock_running'], isTrue);
    expect(snapshot['clock_microseconds'], isNonNegative);
    expect(await tester.runAsync(() => store.load(['other', ...scope.skip(1)])), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.textContaining('Pendientes: 1'), findsOneWidget);
    await tester.tap(find.text('Registro de RCP'));
    await tester.pumpAndSettle();
    expect(find.textContaining('intervalo sin registro'), findsOneWidget);
    expect(find.text('Reconocimiento del paro'), findsNWidgets(2));
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sincronizar pendientes'));
    await tester.pumpAndSettle();
    expect(attempts, hasLength(2));
    expect(attempts.first, attempts.last);
    expect((await tester.runAsync(() => store.load(scope)))!['events'], isEmpty);
  });
}
