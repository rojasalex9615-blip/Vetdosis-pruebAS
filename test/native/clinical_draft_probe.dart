import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:vetdosis_pro/modules/offline/data/android_clinical_cipher.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'package:vetdosis_pro/modules/offline/data/local_database.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/emergency_workspace.dart';

// Retain semantics for adb's accessibility-driven UI capture.
SemanticsHandle? semantics;

/// Isolated synthetic entry point. No Supabase, seeded events or real patients.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  semantics = SemanticsBinding.instance.ensureSemantics();
  try {
    const scope = [
      'native-user',
      'native-clinic',
      'native-patient',
      'native-case',
      'rcp-pending',
    ];
    const cipher = AndroidClinicalCipher();
    final envelope = await cipher.seal({'probe': true}, scope);
    if ((await cipher.open(envelope, scope))['probe'] != true) {
      throw StateError('Native cipher round trip failed');
    }
    try {
      await cipher.open(envelope, ['other-user', ...scope.skip(1)]);
      throw StateError('Cipher accepted a different owner');
    } on PlatformException {
      // Native authenticated encryption rejects a different owner.
    }
    final store = ClinicalDraftStore(await openOfflineDatabase());
    final recovered = await store.load(scope);
    final phase = recovered == null ? 1 : 2;
    runApp(
      MaterialApp(
        home: EmergencyWorkspace(
          patientName: 'Synthetic patient',
          species: 'Canino',
          draftStore: store,
          draftScope: scope,
          episodeId: 'native-episode',
        ),
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
    debugPrint('NATIVE_RCP_UI_READY_$phase');
    if (phase == 1) {
      for (var attempt = 0; attempt < 120; attempt++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        final snapshot = await store.load(scope);
        final events = snapshot?['events'] as List? ?? [];
        if (events.any(
              (row) => row['fields']['notes'] == 'Synthetic_UI_note',
            ) &&
            snapshot!['clock_running'] == true &&
            (snapshot['clock_microseconds'] as int) > 0) {
          debugPrint('NATIVE_DRAFT_STAGE_1_OK');
          return;
        }
      }
      throw StateError('UI did not persist the typed note and running clock');
    }
    final events = recovered!['events'] as List;
    if (!events.any(
          (row) =>
              row['fields']['notes'] == 'Synthetic_UI_note' &&
              row['fields']['author_id'] == scope.first &&
              (row['operation_id'] as String).isNotEmpty,
        ) ||
        recovered['clock_running'] != true ||
        (recovered['clock_microseconds'] as int) <= 0 ||
        (await store.pendingResuscitations(scope[0], scope[1])).length != 1 ||
        (await store.pendingResuscitations(
          'other-user',
          scope[1],
        )).isNotEmpty ||
        (await store.pendingResuscitations(
          scope[0],
          'other-clinic',
        )).isNotEmpty) {
      throw StateError('Restart recovery or scope isolation failed');
    }
    // The driver opens the real RCP route after restart. Inspect its paused UI.
    for (var attempt = 0; attempt < 90; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 1));
      final texts = <String>[];
      void collect(Element element) {
        final widget = element.widget;
        if (widget is Text && widget.data != null) texts.add(widget.data!);
        element.visitChildElements(collect);
      }

      collect(WidgetsBinding.instance.rootElement!);
      if (texts.any((text) => text.contains('intervalo sin registro')) &&
          texts.contains('Iniciar o continuar cronómetro') &&
          texts.any((text) => text.contains('Synthetic_UI_note'))) {
        debugPrint('NATIVE_DRAFT_STAGE_2_OK');
        return;
      }
    }
    throw StateError('Recovered RCP route did not show paused clock and note');
  } catch (error) {
    debugPrint('NATIVE_DRAFT_FAIL ${error.runtimeType}');
  }
}
