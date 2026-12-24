import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/core/telemetry/product_usage_consent_panel.dart';
import 'package:vetdosis_pro/core/telemetry/product_usage_qa_factory.dart';
import 'package:vetdosis_pro/core/telemetry/product_usage_service.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/domain/build_channel.dart';
import 'support/fake_auth.dart';

void main() {
  ProductUsageService Function()? factory({
    bool enabled = true,
    String channel = 'beta',
    String url = betaSupabaseUrl,
  }) => productUsageQaFactory(
    enabled: enabled, channel: channel, backendUrl: url,
    platform: UsagePlatform.android,
  );

  test('QA factory fails closed for absent flag, production channel or non-test URL', () {
    expect(factory(enabled: false), isNull);
    expect(factory(channel: 'production'), isNull);
    expect(factory(channel: ''), isNull);
    expect(factory(url: 'https://example.invalid'), isNull);
    expect(factory(url: '$betaSupabaseUrl/'), isNull);
    expect(factory(), isNotNull);
  });

  test('local mock begins ungranted; accepts exact synthetic notice and resets', () async {
    final newService = factory()!;
    final service = newService();
    expect(await service.foreground(), false);
    expect(await service.refresh(), false);
    final notice = service.notice!;
    expect(notice.text, contains('PRUEBA LOCAL SINTÉTICA'));
    expect(await service.accept(version: notice.version, hash: 'forged'), false);
    expect(await service.accept(version: notice.version, hash: notice.hash), true);
    expect(await service.foreground(), true);
    expect(await service.record(UsageModule.catalog), true);
    expect(await service.withdraw(), true);
    expect(await service.record(UsageModule.catalog), false);
    final second = newService();
    expect(await second.refresh(), false);
    expect(await second.record(UsageModule.catalog), false);
    service.dispose();
    second.dispose();
  });

  testWidgets('signed-in session guard shows synthetic consent, withdrawal stops capture', (tester) async {
    final repository = FakeAuth();
    final auth = AuthViewModel(repository);
    await tester.runAsync(auth.start);
    final newService = factory()!;
    ProductUsageService? injected;
    await tester.pumpWidget(SessionRouteGuard(
      auth: auth,
      usageFactory: () => injected = newService(),
      builder: (context, key) => MaterialApp(
        navigatorKey: key,
        home: Scaffold(body: Builder(builder: (context) {
          final service = ProductUsageScope.maybeOf(context);
          return service == null ? const Text('Sin fixture') :
              SingleChildScrollView(child: ProductUsageConsentPanel(service: service));
        })),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('PRUEBA LOCAL SINTÉTICA'), findsOneWidget);
    expect(injected!.granted, false);
    await tester.tap(find.text('Autorizar analítica'));
    await tester.pumpAndSettle();
    expect(injected!.granted, true);
    await tester.tap(find.text('No autorizar o retirar permiso'));
    await tester.pumpAndSettle();
    expect(injected!.granted, false);
    await tester.pumpWidget(const SizedBox());
    auth.dispose();
    await repository.controller.close();
  });
}
