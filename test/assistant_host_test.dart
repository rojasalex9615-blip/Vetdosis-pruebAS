import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/modules/ai/presentation/assistant_host.dart';
import 'package:vetdosis_pro/modules/ai/presentation/ai_screen.dart';
import 'ai_plans_test.dart' show AiFake, personal;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets(
    'Minimum by default, opt in, drag, minimize and use one main conversation',
    (t) async {
      final repo = AiFake();
      final module = ValueNotifier<String>('Ajustes');
      addTearDown(module.dispose);
      await t.pumpWidget(
        MaterialApp(
          home: ValueListenableBuilder<String>(
            valueListenable: module,
            builder: (_, screen, child) => AssistantHost(
              module: screen,
              scope: 'one',
              openMain: () => module.value = 'Asistente IA',
              chat: AiScreen(repository: repo, member: personal),
              child: Scaffold(
                body: AssistantStage(
                  child: ListView(
                    children: [
                      if (screen == 'Ajustes') const AssistantPreferences(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final bubble = find.byKey(const ValueKey('assistant-bubble'));
      expect(bubble, findsNothing);
      await t.tap(find.text('Asistencia semiintegrada'));
      await t.pumpAndSettle();
      await t.drag(bubble, const Offset(-530, -120));
      await t.pumpAndSettle();
      expect(t.getTopLeft(bubble).dx, lessThan(20));
      module.value = 'Pacientes';
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Asistente · Pacientes'));
      await t.pumpAndSettle();
      final chat = t.state(find.byType(AiScreen));
      await t.tap(find.byTooltip('Ampliar chat'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Reducir chat'), findsOneWidget);
      await t.tap(find.byTooltip('Minimizar chat'));
      await t.pumpAndSettle();
      expect(find.byType(AiScreen), findsNothing);
      await t.tap(bubble);
      await t.pumpAndSettle();
      expect(t.state(find.byType(AiScreen)), same(chat));
      await t.tap(find.byTooltip('Abrir chat principal'));
      await t.pumpAndSettle();
      expect(t.state(find.byType(AiScreen)), same(chat));
      module.value = 'Ajustes';
      await t.pumpAndSettle();
      expect(t.getTopLeft(bubble).dx, lessThan(20));
      await t.tap(find.text('Asistencia mínima'));
      await t.pumpAndSettle();
      expect(bubble, findsNothing);
      expect(find.byType(AiScreen, skipOffstage: false), findsNothing);
    },
  );

  testWidgets('Keyboard, lifecycle, orientation and separate session', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({
      'assistant.ui.v1.one': '{"integrated":true}',
    });
    addTearDown(t.view.reset);
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 800);
    Future<void> mount(String scope) async {
      await t.pumpWidget(
        MaterialApp(
          home: AssistantHost(
            key: ValueKey(scope),
            scope: scope,
            module: 'Inicio',
            openMain: () {},
            chat: const Text('privado'),
            child: const Scaffold(body: AssistantStage(child: SizedBox())),
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    await mount('one');
    final bubble = find.byKey(const ValueKey('assistant-bubble'));
    expect(bubble, findsOneWidget);
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pumpAndSettle();
    expect(bubble, findsNothing);
    t.view.resetViewInsets();
    t.view.physicalSize = const Size(800, 360);
    await t.pumpAndSettle();
    await t.tap(bubble);
    await t.pumpAndSettle();
    expect(find.text('privado'), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(find.text('privado'), findsNothing);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pumpAndSettle();
    await mount('two');
    expect(bubble, findsNothing);
    expect(find.text('privado', skipOffstage: false), findsNothing);
  });
  testWidgets(
    'Android requests are explicit, open the main screen and stop on logout',
    (t) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final calls = <MethodCall>[];
      bool pending = false;
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(AssistantHostState.channel, (
        call,
      ) async {
        calls.add(call);
        return call.method == 'sync'
            ? {'overlay': true, 'notification': true, 'open': pending}
            : null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(
          AssistantHostState.channel,
          null,
        ),
      );
      int openings = 0;
      await t.pumpWidget(
        MaterialApp(
          home: AssistantHost(
            scope: 'private',
            module: 'Ajustes',
            chat: const Text('private message'),
            openMain: () => openings++,
            child: const Scaffold(
              body: AssistantStage(
                child: SingleChildScrollView(child: AssistantPreferences()),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(calls.single.arguments['request'], isNull);
      expect(calls.single.arguments['overlay'], isFalse);
      await t.tap(find.text('Asistencia semiintegrada'));
      await t.pumpAndSettle();
      expect(calls.last.arguments['overlay'], isFalse);
      final external = find.text('Burbuja sobre otras apps');
      await t.ensureVisible(external);
      await t.tap(external);
      await t.pumpAndSettle();
      expect(calls.last.arguments['request'], 'overlay');
      expect(calls.last.arguments.toString(), isNot(contains('private')));
      pending = true;
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pumpAndSettle();
      expect(openings, 1);
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      expect(calls.last.method, 'stop');
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
