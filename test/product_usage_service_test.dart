import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/ai/presentation/ai_screen.dart';
import 'package:vetdosis_pro/modules/ai/domain/ai_repository.dart';
import 'ai_plans_test.dart' show AiFake, personal;
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'support/fake_auth.dart';
import 'package:vetdosis_pro/modules/ai/presentation/dictation_field.dart';
import 'package:vetdosis_pro/modules/patients/application/voice_dictation.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_label_scanner_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/commercial_package_dose_screen.dart';
import 'package:vetdosis_pro/modules/doses/domain/commercial_package_dose.dart';
import 'dose_label_scanner_test.dart' show LabelCatalog, testClinician;
import 'package:vetdosis_pro/core/telemetry/product_usage_consent_panel.dart';
import 'package:vetdosis_pro/core/telemetry/product_usage_service.dart';
import 'package:vetdosis_pro/core/telemetry/product_usage_route_presence.dart';

const noticeText = 'Synthetic optional analytics: daily module presence only.';
final hash = sha256.convert(utf8.encode(noticeText)).toString();

class MemoryWithdrawalStore implements UsageWithdrawalStore, UsageInstanceStore {
  final instances = <String, String>{};
  final Set<String> markers = {};
  @override
  Future<bool> pending(String owner) async => markers.contains(owner);
  @override
  Future<void> mark(String owner) async { markers.add(owner); }
  @override
  Future<void> clear(String owner) async { markers.remove(owner); }
  @override
  Future<String?> readInstance(String owner) async => instances[owner];
  @override
  Future<void> saveInstance(String owner, String value) async { instances[owner] = value; }
  @override
  Future<void> clearInstance(String owner) async { instances.remove(owner); }
}

class Fixture {
  final store = MemoryWithdrawalStore();
  final calls = <(String, Map<String, dynamic>)>[];
  String? owner = 'account-a';
  bool granted = false, available = true, offline = false, wrongHash = false;
  bool featureSupported = true;
  String noticeVersion = 'v1';
  DateTime now = DateTime.utc(2026, 12, 23);
  Completer<dynamic>? acceptGate;
  ProductUsageService service({
    bool publicNoticeOnly = false,
    bool featureQaEnabled = true,
  }) => ProductUsageService(
    publicNoticeOnly: publicNoticeOnly,
    featureQaEnabled: featureQaEnabled,
    platform: UsagePlatform.web,
    accountId: () => owner,
    withdrawalStore: store,
    now: () => now,
    rpc: (name, params) async {
      calls.add((name, params));
      if (offline) throw StateError('offline');
      if (name == 'product_usage_status') {
        return {
          'available': available, 'granted': granted,
          'notice_version': noticeVersion, 'notice_hash': wrongHash ? 'invalid' : hash,
          'notice_content': noticeText,
        };
      }
      if (name == 'product_usage_set_consent') {
        if (params['p_granted'] == true && acceptGate != null) {
          await acceptGate!.future;
        }
        granted = params['p_granted'] == true;
        return granted;
      }
      if (name == 'product_usage_record_feature' && !featureSupported) return false;
      return true;
    },
  );
  Iterable<(String, Map<String, dynamic>)> get featureEvents =>
      calls.where((call) => call.$1 == 'product_usage_record_feature');
  Iterable<(String, Map<String, dynamic>)> get events =>
      calls.where((call) => call.$1 == 'product_usage_record');
}

class FeatureVoiceFake implements VoiceDictation {
  void Function(String)? emit;
  @override
  Future<bool> start(void Function(String) onText, void Function(String) onError) async {
    emit = onText;
    return true;
  }
  @override
  Future<void> stop() async {}
}

class AiUsageFake extends AiFake {
  int sends = 0;
  bool failSend = true;
  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async {
    final data = await super.dashboard(clinic);
    (data['chats'] as List).first['kind'] = AiChatKind.assistant;
    data['connections'] = [
      {'id': 'fixture-connection', 'provider': 'gemini', 'scope': 'personal'},
    ];
    return data;
  }
  @override
  Future<List<Map<String, dynamic>>> models(String connection) async => [
    {'id': 'fixture-model', 'name': 'Modelo de prueba'},
  ];
  @override
  Future<void> send(String chat, String connection, String model, String message,
      String operation, bool personal, bool team) async {
    sends++;
    if (failSend) throw const FormatException('Fallo sintético');
  }
}

void featurePresenceTests() {
  testWidgets('assistant sends only observe successful normal chat receipts', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final f = Fixture()..noticeVersion = 'qa-telemetry-synthetic'..granted = true;
    final usage = f.service();
    await usage.refresh();
    final ai = AiUsageFake();
    await tester.pumpWidget(ProductUsageScope(
      service: usage,
      child: MaterialApp(home: Scaffold(body: SingleChildScrollView(
        child: AiScreen(repository: ai, member: personal, preferredProvider: 'gemini'),
      ))),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, 'Historial'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mi chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Elegir proveedor y modelo'));
    await tester.pumpAndSettle();
    final dropdown = find.widgetWithText(DropdownButtonFormField<String>, 'Modelo');
    await tester.ensureVisible(dropdown);
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modelo de prueba').last);
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('Opciones del chat'))).pop();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Mensaje sintético');
    await tester.pumpAndSettle();
    expect(f.featureEvents, isEmpty);
    await tester.tap(find.text('Autorizo enviar este mensaje y el contexto elegido al proveedor seleccionado.'));
    await tester.pumpAndSettle();
    final send = find.byKey(const ValueKey('ai-send'));
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(ai.sends, 1);
    expect(f.featureEvents, isEmpty);
    ai.failSend = false;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(ai.sends, 2);
    expect(f.featureEvents.map((e) => e.$2).toList(), [
      {'p_feature': 'feature_ai_send_done', 'p_platform': 'web'},
    ]);
    expect(tester.takeException(), isNull);
  });

  test('calculation observes one terminal outcome and only fixed keys', () async {
    final f = Fixture()..noticeVersion = 'qa-telemetry-synthetic'..granted = true;
    final s = f.service();
    expect(s.beginCalculation(), isNull);
    await s.refresh();
    final cancelled = s.beginCalculation();
    expect(cancelled, isNotNull);
    expect(f.featureEvents, isEmpty);
    final result = s.beginCalculation()!;
    result(UsageCalculationOutcome.result);
    result(UsageCalculationOutcome.blocked);
    s.beginCalculation()?.call(UsageCalculationOutcome.result);
    await s.record(UsageModule.calculator);
    expect(f.featureEvents.map((e) => e.$2).toList(), [
      {'p_feature': 'feature_calculation_result', 'p_platform': 'web'},
    ]);
    s.beginCalculation()?.call(UsageCalculationOutcome.blocked);
    await s.record(UsageModule.calculator);
    expect(f.featureEvents.map((e) => e.$2).toList(), [
      {'p_feature': 'feature_calculation_result', 'p_platform': 'web'},
      {'p_feature': 'feature_calculation_blocked', 'p_platform': 'web'},
    ]);
    await s.withdraw();
    await s.refresh();
    await s.accept(version: f.noticeVersion, hash: hash);
    cancelled!(UsageCalculationOutcome.result);
    await s.record(UsageModule.calculator);
    expect(f.featureEvents.length, 2);
  });

  testWidgets('commercial calculation reports explicit outcome, not opening or edit', (tester) async {
    final f = Fixture()..noticeVersion = 'qa-telemetry-synthetic'..granted = true;
    final s = f.service();
    await s.refresh();
    await tester.pumpWidget(ProductUsageScope(
      service: s,
      child: const MaterialApp(home: CommercialPackageDoseScreen()),
    ));
    await tester.pumpAndSettle();
    Future<void> field(String name, String value) async {
      final target = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == name,
      );
      await tester.ensureVisible(target);
      await tester.enterText(target, value);
      await tester.pumpAndSettle();
    }
    final button = find.text('Calcular cantidad según empaque');
    await field('Nombre comercial', 'Fixture aritmético');
    expect(f.featureEvents, isEmpty);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Selecciona explícitamente la unidad del empaque antes de calcular.'), findsOneWidget);
    expect(f.featureEvents.map((e) => e.$2).toList(), [
      {'p_feature': 'feature_calculation_blocked', 'p_platform': 'web'},
    ]);
    await field('Presentación / concentración del empaque', 'Presentación ficticia');
    await field('Posología literal del empaque', 'Ejemplo aritmético ficticio sin uso clínico');
    await field('Especie indicada', 'Fixture');
    await field('Vía de administración indicada', 'Fixture');
    await field('Intervalo o frecuencia indicada', 'Fixture');
    await field('Peso del animal (kg)', '10');
    await field('Cantidad indicada en el empaque', '1');
    await field('Por cada cuántos kg', '10');
    final unit = find.byType(DropdownButtonFormField<CommercialPackageUnit>);
    await tester.ensureVisible(unit);
    await tester.tap(unit);
    await tester.pumpAndSettle();
    await tester.tap(find.text(CommercialPackageUnit.ml.label).last);
    await tester.pumpAndSettle();
    final confirm = find.text('La pauta del empaque es proporcional al peso');
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(f.featureEvents.length, 1);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Cantidad aritmética del producto'), findsOneWidget);
    expect(f.featureEvents.map((e) => e.$2).toList(), [
      {'p_feature': 'feature_calculation_blocked', 'p_platform': 'web'},
      {'p_feature': 'feature_calculation_result', 'p_platform': 'web'},
    ]);
    expect(tester.takeException(), isNull);
  });

  test('feature requires QA consent, sends fixed payload, deduplicates and fails independently', () async {
    final f = Fixture()..noticeVersion = 'qa-telemetry-synthetic'..granted = true;
    final s = f.service();
    expect(s.beginFeature(UsageFeature.dictationText), isNull);
    await s.refresh();
    final observe = s.beginFeature(UsageFeature.dictationText);
    expect(observe, isNotNull);
    expect(f.featureEvents, isEmpty);
    observe?.call();
    observe?.call();
    s.beginFeature(UsageFeature.dictationText)?.call();
    await s.record(UsageModule.catalog);
    expect(f.featureEvents.length, 1);
    expect(f.featureEvents.single.$2, {
      'p_feature': 'feature_dictation_text', 'p_platform': 'web',
    });
    f.featureSupported = false;
    s.beginFeature(UsageFeature.ocrText)?.call();
    expect(await s.record(UsageModule.calculator), true);
    expect(s.granted, true);
    final stale = s.beginFeature(UsageFeature.ocrText);
    expect(stale, isNotNull);
    await s.withdraw();
    await s.refresh();
    await s.accept(version: f.noticeVersion, hash: hash);
    final count = f.featureEvents.length;
    stale!();
    await s.record(UsageModule.catalog);
    expect(f.featureEvents.length, count);
    final ordinary = Fixture()..granted = true;
    final ordinaryService = ordinary.service();
    await ordinaryService.refresh();
    expect(ordinaryService.beginFeature(UsageFeature.ocrText), isNull);
    expect(ordinary.featureEvents, isEmpty);
  });

  testWidgets('dictation records received nonempty text, not opening or typing', (tester) async {
    final f = Fixture()..noticeVersion = 'qa-telemetry-synthetic'..granted = true;
    final s = f.service();
    await s.refresh();
    final voice = FeatureVoiceFake();
    final controller = TextEditingController();
    await tester.pumpWidget(ProductUsageScope(service:s, child:MaterialApp(
      home:Scaffold(body:DictationField(controller:controller,label:'Borrador',voice:voice)),
    )));
    await tester.enterText(find.byType(TextField), 'manual synthetic');
    await tester.tap(find.text('Dictar texto'));
    await tester.pumpAndSettle();
    expect(f.featureEvents, isEmpty);
    voice.emit!('   ');
    await tester.pumpAndSettle();
    expect(f.featureEvents, isEmpty);
    voice.emit!('synthetic speech');
    voice.emit!('synthetic speech repeated');
    await tester.pumpAndSettle();
    expect(f.featureEvents.length, 1);
    expect(f.featureEvents.single.$2, {
      'p_feature': 'feature_dictation_text', 'p_platform': 'web',
    });
    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });

  testWidgets('OCR records only nonempty recognition, not cancellation or empty result', (tester) async {
    final f = Fixture()..noticeVersion = 'qa-telemetry-synthetic'..granted = true;
    final s = f.service();
    await s.refresh();
    String? output;
    await tester.pumpWidget(ProductUsageScope(service:s, child:MaterialApp(
      home:Scaffold(body:SingleChildScrollView(child:DoseLabelScannerScreen(
        member:testClinician,catalogRepository:LabelCatalog(),reader:(_) async => output,
      ))),
    )));
    await tester.pumpAndSettle();
    final button = find.text('Tomar foto de etiqueta');
    for(final result in <String?>[null, '   ', 'synthetic label']) {
      output = result;
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(f.featureEvents.length, result == 'synthetic label' ? 1 : 0);
    }
    expect(f.featureEvents.single.$2, {
      'p_feature': 'feature_ocr_text', 'p_platform': 'web',
    });
  });
}

void main() {
  featurePresenceTests();
  test('no capture without exact published notice and explicit authorization', () async {
    final f = Fixture();
    final s = f.service();
    expect(await s.record(UsageModule.calculator), false);
    expect(f.calls, isEmpty);
    expect(await s.accept(version: 'v1', hash: hash), false);
    expect(await s.refresh(), false);
    expect(s.notice?.text, noticeText);
    expect(await s.accept(version: 'v1', hash: 'forged'), false);
    expect(await s.accept(version: 'v1', hash: hash), true);
    expect(await s.record(UsageModule.calculator), true);
    expect(await s.record(UsageModule.calculator), true);
    expect(f.events.length, 1);
    expect(f.events.single.$2, {'p_module': 'calculator', 'p_platform': 'web'});
  });

  test('withdrawal persists offline and is retried before new service allows capture', () async {
    final f = Fixture()..granted = true;
    final s = f.service();
    expect(await s.refresh(), true);
    f.offline = true;
    expect(await s.record(UsageModule.calculator), false);
    expect(await s.withdraw(), false);
    expect(f.store.markers, {'account-a'});
    s.dispose();
    f.offline = false;
    final next = f.service();
    expect(await next.refresh(), false);
    expect(f.granted, false);
    expect(f.store.markers, isEmpty);
    expect(await next.record(UsageModule.calculator), false);
  });

  test('in-flight acceptance cannot reverse a later withdrawal', () async {
    final f = Fixture()..acceptGate = Completer<dynamic>();
    final s = f.service();
    await s.refresh();
    final accept = s.accept(version: 'v1', hash: hash);
    await Future<void>.delayed(Duration.zero);
    final withdraw = s.withdraw();
    expect(await s.record(UsageModule.appOpen), false);
    f.acceptGate!.complete(true);
    expect(await accept, false);
    expect(await withdraw, true);
    expect(f.granted, false);
  });

  test('same-day retry is bounded and old-day activity is not replayed', () async {
    final f = Fixture()..granted = true;
    final s = f.service();
    await s.refresh();
    f.offline = true;
    expect(await s.record(UsageModule.calculator), false);
    f.offline = false;
    expect(await s.record(UsageModule.appOpen), true);
    expect(f.events.map((x) => x.$2['p_module']), ['calculator', 'calculator', 'app_open']);
    f.offline = true;
    await s.record(UsageModule.catalog);
    f.now = f.now.add(const Duration(days: 1));
    f.offline = false;
    await s.record(UsageModule.appOpen);
    expect(f.events.last.$2['p_module'], 'app_open');
    expect(f.events.where((x) => x.$2['p_module'] == 'catalog').length, 1);
  });

  test('malformed notice and account change fail closed', () async {
    final f = Fixture()..granted = true..wrongHash = true;
    final s = f.service();
    expect(await s.refresh(), false);
    expect(await s.record(UsageModule.appOpen), false);
    f.wrongHash = false;
    expect(await s.refresh(), true);
    f.owner = 'account-b';
    expect(await s.record(UsageModule.appOpen), false);
    expect(await s.withdraw(), false);
    expect(f.events, isEmpty);
  });

  test('foreground lifecycle identifies opt-in account instances and 30-minute sessions', () async {
    final f = Fixture();
    final s = f.service();
    expect(await s.foreground(), false);
    expect(f.store.instances, isEmpty);
    f.granted = true;
    expect(await s.refresh(), true);
    expect(await s.foreground(), true);
    List<(String, Map<String, dynamic>)> lifecycle() => f.calls.where((x) => x.$1 == 'product_usage_record_lifecycle').toList();
    expect(lifecycle().map((x) => x.$2['p_kind']), ['first_open','session_start']);
    final instance = f.store.instances['account-a'];
    expect(instance, isNotNull);
    s.background();
    f.now = f.now.add(const Duration(minutes: 29));
    await s.foreground();
    expect(lifecycle().length, 2);
    s.background();
    f.now = f.now.add(const Duration(minutes: 30));
    await s.foreground();
    expect(lifecycle().length, 3);
    expect(lifecycle().last.$2['p_instance'], instance);
    expect(lifecycle().last.$2['p_session'], isNot(lifecycle()[1].$2['p_session']));
    await s.withdraw();
    expect(f.store.instances, isEmpty);
  });

  testWidgets('signed-in Shell guard is inert without opt-in and disposes on account switch', (tester) async {
    final repository = FakeAuth();
    final auth = AuthViewModel(repository);
    await tester.runAsync(auth.start);
    final f = Fixture()..owner = repository.userId;
    final service = f.service();
    await tester.pumpWidget(SessionRouteGuard(
      auth: auth,
      usageFactory: () => service,
      builder: (context, key) => MaterialApp(
        navigatorKey: key,
        home: const Scaffold(body: Text('Synthetic shell')),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Synthetic shell'), findsOneWidget);
    expect(f.events, isEmpty);
    expect(f.store.instances, isEmpty);
    repository.userId = null;
    f.owner = null;
    repository.controller.add(null);
    await tester.pumpAndSettle();
    expect(await service.record(UsageModule.appOpen), false);
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
    await repository.controller.close();
  });

  testWidgets('mounted route observer sends only an authorized enum view', (tester) async {
    final f = Fixture()..granted = true;
    final service = f.service();
    await service.refresh();
    Widget render(UsageModule? module) => MaterialApp(
      home: ProductUsageScope(service: service,
        child: ProductUsageRoutePresence(
          module: module,
          child: const Scaffold(body: Text('Synthetic module')),
        ),
      ),
    );
    await tester.pumpWidget(render(null));
    await tester.pumpAndSettle();
    expect(f.events, isEmpty);
    await tester.pumpWidget(render(productUsageModuleForScreen('Vademécum')));
    await tester.pumpAndSettle();
    expect(f.events.single.$2, {'p_module':'catalog','p_platform':'web'});
    await tester.pumpWidget(render(null));
    await tester.pumpAndSettle();
    expect(f.events.length, 1);
    expect(productUsageModuleForScreen('synthetic private name'), isNull);
  });

  test('public beta rejects synthetic notices even when server claims grant', () async {
    final f = Fixture()
      ..noticeVersion = 'qa-telemetry-synthetic'
      ..granted = true;
    final s = f.service(publicNoticeOnly: true, featureQaEnabled: true);
    expect(await s.refresh(), false);
    expect(s.notice, isNull);
    expect(await s.accept(version: f.noticeVersion, hash: hash), false);
    expect(await s.foreground(), false);
    expect(await s.record(UsageModule.catalog), false);
    expect(s.beginFeature(UsageFeature.dictationText), isNull);
    expect(f.events, isEmpty);
    expect(f.featureEvents, isEmpty);
    expect(f.calls.map((c) => c.$1), ['product_usage_status']);
  });

  test('public beta sends basic telemetry only after valid notice consent and stops on withdrawal', () async {
    final f = Fixture()..noticeVersion = 'beta-analytics-20270101-v1';
    final s = f.service(publicNoticeOnly: true, featureQaEnabled: true);
    expect(await s.refresh(), false);
    expect(await s.foreground(), false);
    expect(f.events, isEmpty);
    expect(await s.accept(version: f.noticeVersion, hash: 'wrong'), false);
    expect(await s.accept(version: f.noticeVersion, hash: hash), true);
    expect(await s.foreground(), true);
    expect(await s.record(UsageModule.catalog), true);
    expect(await s.record(UsageModule.catalog), true);
    for (final feature in UsageFeature.values) {
      expect(s.beginFeature(feature), isNull);
    }
    expect(s.beginCalculation(), isNull);
    expect(f.featureEvents, isEmpty);
    expect(f.events.map((c) => c.$2), [
      {'p_module':'app_open','p_platform':'web'},
      {'p_module':'catalog','p_platform':'web'},
    ]);
    expect(f.calls.where((c) => c.$1 == 'product_usage_record_lifecycle')
        .map((c) => c.$2['p_kind']), ['first_open','session_start']);
    expect(await s.withdraw(), true);
    expect(await s.foreground(), false);
    expect(await s.record(UsageModule.calculator), false);
    expect(f.events.length, 2);
    expect(f.store.instances, isEmpty);
  });

  test('feature QA flag is independently false even with synthetic notice grant', () async {
    final f = Fixture()..noticeVersion = 'qa-telemetry-synthetic'..granted = true;
    final s = f.service(featureQaEnabled: false);
    expect(await s.refresh(), true);
    expect(s.beginFeature(UsageFeature.ocrText), isNull);
    expect(f.featureEvents, isEmpty);
  });

  testWidgets('consent panel presents exact notice and separate withdrawal', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final f = Fixture()..noticeVersion = 'beta-analytics-20270101-v1';
    final s = f.service(publicNoticeOnly: true, featureQaEnabled: false);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: ProductUsageConsentPanel(service: s)),
    ));
    await tester.pumpAndSettle();
    expect(find.text(noticeText), findsOneWidget);
    expect(f.events, isEmpty);
    await tester.tap(find.text('Autorizar analítica'));
    await tester.pumpAndSettle();
    expect(s.granted, true);
    expect(f.events.map((x) => x.$2['p_module']), ['app_open']);
    expect(f.calls.where((x) => x.$1 == 'product_usage_record_lifecycle')
        .map((x) => x.$2['p_kind']), ['first_open','session_start']);
    await tester.tap(find.text('No autorizar o retirar permiso'));
    await tester.pumpAndSettle();
    expect(s.granted, false);
    expect(await s.record(UsageModule.calculator), false);
    expect(f.events.length, 1);
    expect(f.store.instances, isEmpty);
  });
}
