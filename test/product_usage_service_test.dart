import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'support/fake_auth.dart';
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
  DateTime now = DateTime.utc(2026, 12, 23);
  Completer<dynamic>? acceptGate;
  ProductUsageService service() => ProductUsageService(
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
          'notice_version': 'v1', 'notice_hash': wrongHash ? 'invalid' : hash,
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
      return true;
    },
  );
  Iterable<(String, Map<String, dynamic>)> get events =>
      calls.where((call) => call.$1 == 'product_usage_record');
}

void main() {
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

  testWidgets('consent panel presents exact notice and separate withdrawal', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final f = Fixture();
    final s = f.service();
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
