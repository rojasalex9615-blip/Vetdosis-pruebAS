// Candidate only: no automatic instrumentation or activation.
import 'package:supabase_flutter/supabase_flutter.dart';

enum UsageModule {
  appOpen('app_open'), catalog('catalog'), calculator('calculator'),
  assistant('assistant'), patients('patients'), agenda('agenda'),
  hospital('hospital'), inventory('inventory'), cash('cash'),
  groupI('group_i'), emergency('emergency'), rcp('rcp'),
  anesthesia('anesthesia'), toxicology('toxicology'),
  production('production'), exotics('exotics'), scanner('scanner');

  const UsageModule(this.wire);
  final String wire;
}

enum UsagePlatform { android, ios, web, other }

typedef UsageRpc = Future<dynamic> Function(String name, Map<String, dynamic> params);

/// Fail closed. No free text, clinical payload, offline queue or automatic
/// collection. Instantiate per authenticated account and dispose on logout.
class ProductUsageService {
  ProductUsageService({required UsageRpc rpc, required this.platform,
    required String? Function() accountId})
      : _rpc = rpc, _accountId = accountId, _owner = accountId();

  factory ProductUsageService.supabase(SupabaseClient client, UsagePlatform platform) =>
      ProductUsageService(
        rpc: (name, params) async => await client.rpc(name, params: params),
        platform: platform,
        accountId: () => client.auth.currentUser?.id,
      );

  final UsageRpc _rpc;
  final String? Function() _accountId;
  final String? _owner;
  final UsagePlatform platform;
  bool _granted = false;
  bool _disposed = false;
  int _generation = 0;
  bool get _valid => !_disposed && _owner != null && _accountId() == _owner;
  bool get granted => _valid && _granted;

  Future<bool> refresh() async {
    final generation = ++_generation;
    _granted = false;
    if (!_valid) return false;
    try {
      final status = await _rpc('product_usage_status', {});
      if (_valid && generation == _generation && status is Map) {
        _granted = status['available'] == true && status['granted'] == true;
      }
    } catch (_) { /* Analytics must never interrupt clinical work. */ }
    return granted;
  }

  /// Call only from explicit consent UI with the notice actually displayed.
  Future<bool> accept({required String version, required String hash}) async {
    final generation = ++_generation;
    _granted = false;
    if (!_valid || version.isEmpty || hash.isEmpty) return false;
    try {
      final result = await _rpc('product_usage_set_consent', {
        'p_granted': true, 'p_notice_version': version, 'p_notice_hash': hash,
      });
      if (_valid && generation == _generation) _granted = result == true;
    } catch (_) {}
    return granted;
  }

  /// Returns false on transport failure; UI must show withdrawal not synced
  /// and retry explicitly. Local capture stops immediately regardless.
  Future<bool> withdraw() async {
    ++_generation;
    _granted = false;
    if (!_valid) return false;
    try {
      final result = await _rpc('product_usage_set_consent', {
        'p_granted': false, 'p_notice_version': null, 'p_notice_hash': null,
      });
      return _valid && result == false;
    } catch (_) { return false; }
  }

  Future<bool> record(UsageModule module) async {
    if (!granted) return false;
    final generation = _generation;
    try {
      final result = await _rpc('product_usage_record', {
        'p_module': module.wire, 'p_platform': platform.name,
      });
      return granted && generation == _generation && result == true;
    } catch (_) { return false; }
  }

  void dispose() {
    ++_generation;
    _granted = false;
    _disposed = true;
  }
}
