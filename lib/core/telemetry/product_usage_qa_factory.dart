import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../modules/core/domain/build_channel.dart';
import 'product_usage_service.dart';

/// QA only. With the flag disabled or any non-approved build/backend, returns
/// null. No Supabase client, real user ID, persistent storage or network is
/// available to this fixture. Do not distribute this flag in signed releases.
ProductUsageService Function()? productUsageQaFactory({
  required bool enabled,
  required String channel,
  required String backendUrl,
  required UsagePlatform platform,
}) {
  if (!enabled || channel != 'beta' || backendUrl != betaSupabaseUrl) {
    return null;
  }
  return () => _localFixture(platform);
}

const _version = 'qa-local-only-v1';
const _notice = 'PRUEBA LOCAL SINTÉTICA: no es el aviso de privacidad publicado. '
    'Este consentimiento de ejemplo no habilita analítica real. '
    'Los eventos de prueba se descartan; nada se transmite ni persiste.';
final _hash = sha256.convert(utf8.encode(_notice)).toString();

ProductUsageService _localFixture(UsagePlatform platform) {
  var authorized = false;
  return ProductUsageService(
    accountId: () => 'qa-memory-only',
    platform: platform,
    withdrawalStore: _MemoryFixtureStore(),
    rpc: (method, params) async {
      switch (method) {
        case 'product_usage_status':
          return {
            'available': true,
            'granted': authorized,
            'notice_version': _version,
            'notice_hash': _hash,
            'notice_content': _notice,
          };
        case 'product_usage_set_consent':
          if (params['p_granted'] == false) {
            authorized = false;
            return false;
          }
          authorized = params['p_granted'] == true &&
              params['p_notice_version'] == _version &&
              params['p_notice_hash'] == _hash;
          return authorized;
        case 'product_usage_record':
        case 'product_usage_record_lifecycle':
          // Return a simulated receipt without retaining a payload or count.
          return authorized;
        default:
          return false;
      }
    },
  );
}

class _MemoryFixtureStore implements UsageWithdrawalStore, UsageInstanceStore {
  bool _pending = false;
  String? _instance;

  @override
  Future<bool> pending(String owner) async => _pending;

  @override
  Future<void> mark(String owner) async { _pending = true; }

  @override
  Future<void> clear(String owner) async { _pending = false; }

  @override
  Future<String?> readInstance(String owner) async => _instance;

  @override
  Future<void> saveInstance(String owner, String value) async { _instance = value; }

  @override
  Future<void> clearInstance(String owner) async { _instance = null; }
}
