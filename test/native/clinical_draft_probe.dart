import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vetdosis_pro/modules/offline/data/android_clinical_cipher.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'package:vetdosis_pro/modules/offline/data/local_database.dart';
import 'package:vetdosis_pro/modules/emergency/domain/resuscitation_record.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/resuscitation_screen.dart';

/// Synthetic, isolated emulator entry point. It never initializes Supabase.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: Scaffold(body: Text('Native draft QA'))));
  try {
    const scope = [
      'native-user',
      'native-clinic',
      'native-patient',
      'native-case',
      'rcp-pending',
    ];
    final event = ResuscitationEvent(
      id: 'native-event',
      episodeId: 'native-episode',
      authorId: scope.first,
      kind: ResuscitationEventKind.note,
      observedAt: DateTime.utc(2026),
      recordedAt: DateTime.utc(2026),
      notes: 'Synthetic QA',
    );
    final expected = <String, Object?>{
      'episode_id': 'native-episode',
      'clock_microseconds': 12000000,
      'clock_running': true,
      'events': [
        {
          'kind': 'rcp',
          'operation_id': 'a' * 48,
          'attempted': true,
          'fields': {...event.toJson(), 'label': 'Synthetic QA'},
        },
      ],
    };
    const cipher = AndroidClinicalCipher();
    final envelope = await cipher.seal(expected, scope);
    if (jsonEncode(await cipher.open(envelope, scope)) !=
        jsonEncode(expected)) {
      throw StateError('Native cipher round trip failed');
    }
    try {
      await cipher.open(envelope, ['other-user', ...scope.skip(1)]);
      throw StateError('Cipher accepted a different owner');
    } on PlatformException {
      // Android Keystore must reject mismatched authenticated context.
    }
    final database = await openOfflineDatabase();
    final store = ClinicalDraftStore(database);
    final recovered = await store.load(scope);
    if (recovered == null) {
      await store.save(scope, expected);
      debugPrint('NATIVE_DRAFT_STAGE_1_OK');
      return;
    }
    if (jsonEncode(recovered) != jsonEncode(expected)) {
      throw StateError('Process restart changed the draft');
    }
    if ((await store.pendingResuscitations(scope[0], scope[1])).length != 1 ||
        (await store.pendingResuscitations(
          'other-user',
          scope[1],
        )).isNotEmpty ||
        (await store.pendingResuscitations(
          scope[0],
          'other-clinic',
        )).isNotEmpty) {
      throw StateError('Native recovery index isolation failed');
    }
    runApp(
      MaterialApp(
        home: ResuscitationScreen(
          episodeId: event.episodeId,
          caseId: scope[3],
          authorId: scope.first,
          initialEvents: [
            ResuscitationEvent.fromJson(
              Map<String, dynamic>.from(
                (recovered['events'] as List).single['fields'] as Map,
              ),
            ),
          ],
          elapsedMicroseconds: recovered['clock_microseconds'] as int,
          clockInterrupted: recovered['clock_running'] == true,
        ),
      ),
    );
    await WidgetsBinding.instance.endOfFrame;
    final texts = <String>[];
    void collect(Element element) {
      final widget = element.widget;
      if (widget is Text && widget.data != null) texts.add(widget.data!);
      element.visitChildElements(collect);
    }

    collect(WidgetsBinding.instance.rootElement!);
    if (!texts.contains('00:12') ||
        !texts.any((text) => text.contains('intervalo sin registro'))) {
      throw StateError('Native recovered RCP screen is incomplete');
    }
    debugPrint('NATIVE_DRAFT_STAGE_2_OK');
  } catch (error) {
    debugPrint('NATIVE_DRAFT_FAIL ${error.runtimeType}');
  }
}
