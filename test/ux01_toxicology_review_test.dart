import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/ai/presentation/dictation_field.dart';
import 'package:vetdosis_pro/modules/patients/application/voice_dictation.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/toxicology_screen.dart';

class FakeVoice implements VoiceDictation {
  int starts = 0;
  int stops = 0;
  bool failStop = false;
  void Function(String)? emit;
  @override
  Future<bool> start(void Function(String) onText,
      void Function(String) onError) async {
    starts++;
    emit = onText;
    return true;
  }

  @override
  Future<void> stop() async {
    stops++;
    if (failStop) throw StateError('synthetic stop failure');
  }
}

void main() {
  testWidgets('dictation requires consent and explicit incorporation',
      (tester) async {
    final voice = FakeVoice();
    final controller = TextEditingController(text: 'Original');
    await tester.pumpWidget(MaterialApp(home: Scaffold(body:
      DictationField(controller: controller, label: 'Nota', voice: voice))));
    await tester.tap(find.text('Dictar texto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(voice.starts, 0);
    await tester.tap(find.text('Dictar texto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Autorizar micrófono'));
    await tester.pumpAndSettle();
    expect(voice.starts, 1);
    voice.emit!('Borrador');
    await tester.pump();
    expect(controller.text, 'Original');
    await tester.tap(find.text('Detener dictado'));
    await tester.pumpAndSettle();
    voice.emit!('Resultado tardío');
    await tester.pump();
    expect(find.text('Resultado tardío'), findsNothing);
    expect(controller.text, 'Original');
    await tester.ensureVisible(find.text('Incorporar transcripción'));
    await tester.tap(find.text('Incorporar transcripción'));
    await tester.pumpAndSettle();
    expect(controller.text, 'Original\nBorrador');
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('failed stop blocks restart and incorporation until retry succeeds',
      (tester) async {
    final voice = FakeVoice()..failStop = true;
    final controller = TextEditingController(text: 'Original');
    final listeningStates = <bool>[];
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: DictationField(controller: controller, label: 'Nota', voice: voice,
        onListening: listeningStates.add)))));
    await tester.tap(find.text('Dictar texto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Autorizar micrófono'));
    await tester.pumpAndSettle();
    voice.emit!('Borrador');
    await tester.pump();
    await tester.tap(find.text('Detener dictado'));
    await tester.pumpAndSettle();
    expect(listeningStates, [true]);
    expect(voice.starts, 1);
    expect(find.text('Dictar texto'), findsNothing);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton,
        'Incorporar transcripción')).onPressed, isNull);
    voice.emit!('Tardío');
    await tester.pump();
    expect(find.text('Tardío'), findsNothing);
    voice.failStop = false;
    await tester.ensureVisible(find.text('Reintentar detención'));
    await tester.tap(find.text('Reintentar detención'));
    await tester.pumpAndSettle();
    expect(voice.stops, 2);
    expect(voice.starts, 1);
    expect(listeningStates, [true, false]);
    await tester.ensureVisible(find.text('Incorporar transcripción'));
    await tester.tap(find.text('Incorporar transcripción'));
    await tester.pumpAndSettle();
    expect(controller.text, 'Original\nBorrador');
    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('production and integration hide staged toxicology access',
      (tester) async {
    for (final channel in ['production', 'integration', '']) {
      await tester.pumpWidget(MaterialApp(home:
        ToxicologyScreen(species: 'Cabra', reviewChannel: channel)));
      expect(find.text('Consultar referencias no validadas'), findsNothing);
    }
  });

  testWidgets('beta reference dialog needs opt-in and leaves form untouched',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home:
      ToxicologyScreen(species: 'Cabra', reviewChannel: 'beta')));
    const labels = [
      'Agente sospechoso o confirmado',
      'Producto y concentración',
      'Vía de exposición',
      'Cantidad estimada y unidad',
      'Fecha y hora de exposición',
      'Manifestaciones clínicas',
      'Pruebas diagnósticas',
      'Actuaciones realizadas',
      'Respuesta y seguimiento',
    ];
    for (var i = 0; i < labels.length; i++) {
      final field = find.widgetWithText(TextField, labels[i]);
      await tester.scrollUntilVisible(field, 150,
          scrollable: find.byType(Scrollable).first);
      await tester.enterText(field, 'Dato sintético ${i + 1}');
      await tester.pump();
    }
    FocusManager.instance.primaryFocus?.unfocus();
    tester.testTextInput.hide();
    await tester.pumpAndSettle();
    final formScrollable = find.descendant(of: find.byType(ListView),
        matching: find.byType(Scrollable)).first;
    tester.state<ScrollableState>(formScrollable).position.jumpTo(0);
    await tester.pumpAndSettle();
    final referenceButton = find.text('Consultar referencias no validadas');
    await tester.ensureVisible(referenceButton);
    await tester.tap(referenceButton);
    await tester.pumpAndSettle();
    expect(find.text('Biblioteca toxicológica en revisión'), findsOneWidget);
    expect(find.text('Buscar agente o sinónimo'), findsNothing);
    await tester.tap(find.text('Abrir catálogo ampliado para revisión'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Buscar agente o sinónimo'), 'Senecio');
    await tester.pumpAndSettle();
    expect(find.textContaining('Senecio'), findsWidgets);
    await tester.tap(find.text('Cerrar referencias'));
    await tester.pumpAndSettle();
    tester.state<ScrollableState>(formScrollable).position.jumpTo(0);
    await tester.pumpAndSettle();
    for (var i = 0; i < labels.length; i++) {
      final field = find.widgetWithText(TextField, labels[i]);
      await tester.scrollUntilVisible(field, 150,
          scrollable: find.byType(Scrollable).first);
      expect(tester.widget<TextField>(field).controller!.text,
          'Dato sintético ${i + 1}', reason: labels[i]);
    }
  });
}
