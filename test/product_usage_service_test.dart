import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/telemetry/product_usage_service.dart';

void main() {
  test('no events before consent; only enumerated payload after consent', () async {
    final calls = <String>[];
    final service = ProductUsageService(platform: UsagePlatform.android,
      accountId: () => 'account-a', rpc: (name, params) async {
        calls.add(name);
        if (name == 'product_usage_record') {
          expect(params, {'p_module': 'calculator', 'p_platform': 'android'});
        }
        return true;
      });
    expect(await service.record(UsageModule.calculator), false);
    expect(calls, isEmpty);
    expect(await service.accept(version: 'v1', hash: 'hash'), true);
    expect(await service.record(UsageModule.calculator), true);
    expect(calls, ['product_usage_set_consent', 'product_usage_record']);
  });

  test('withdrawal failure stops local capture', () async {
    final service = ProductUsageService(platform: UsagePlatform.web,
      accountId: () => 'a', rpc: (name, params) async {
        if (params['p_granted'] == false) throw StateError('offline');
        return true;
      });
    await service.accept(version: 'v1', hash: 'hash');
    expect(await service.withdraw(), false);
    expect(await service.record(UsageModule.appOpen), false);
  });

  test('account switch blocks capture', () async {
    String? account = 'a';
    final service = ProductUsageService(platform: UsagePlatform.web,
      accountId: () => account, rpc: (_, _) async => true);
    await service.accept(version: 'v1', hash: 'hash');
    account = 'b';
    expect(await service.record(UsageModule.appOpen), false);
  });

  test('unavailable policy fails closed', () async {
    final service = ProductUsageService(platform: UsagePlatform.web,
      accountId: () => 'a', rpc: (_, _) async =>
        {'available': false, 'granted': true});
    expect(await service.refresh(), false);
    expect(await service.record(UsageModule.appOpen), false);
  });
}
