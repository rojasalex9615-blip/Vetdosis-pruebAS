import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum UsageModule {
  appOpen('app_open'),
  catalog('catalog'),
  calculator('calculator'),
  assistant('assistant'),
  patients('patients'),
  agenda('agenda'),
  hospital('hospital'),
  inventory('inventory'),
  cash('cash'),
  groupI('group_i'),
  emergency('emergency'),
  rcp('rcp'),
  anesthesia('anesthesia'),
  toxicology('toxicology'),
  production('production'),
  exotics('exotics'),
  scanner('scanner');

  const UsageModule(this.wire);
  final String wire;
}

/// Result-level observations are distinct from module openings. No user
/// content or clinical parameters can be accepted by this API.
enum UsageFeature {
  dictationText('feature_dictation_text'),
  ocrText('feature_ocr_text'),
  calculationResult('feature_calculation_result'),
  calculationBlocked('feature_calculation_blocked'),
  aiSendDone('feature_ai_send_done'),
  localToolOpen('feature_local_tool_open'),
  localRecordSaved('feature_local_record_saved');

  const UsageFeature(this.wire);
  final String wire;
}

/// A terminal local UI state, not a clinical approval or a count of attempts.
enum UsageCalculationOutcome { result, blocked }

enum UsagePlatform { android, ios, web, other }

typedef UsageRpc = Future<dynamic> Function(String name, Map<String, dynamic> params);

abstract interface class UsageWithdrawalStore {
  Future<bool> pending(String owner);
  Future<void> mark(String owner);
  Future<void> clear(String owner);
}

abstract interface class UsageInstanceStore {
  Future<String?> readInstance(String owner);
  Future<void> saveInstance(String owner, String value);
  Future<void> clearInstance(String owner);
}

class PreferencesUsageWithdrawalStore
    implements UsageWithdrawalStore, UsageInstanceStore {
  PreferencesUsageWithdrawalStore(this.preferences);
  final SharedPreferencesAsync preferences;
  String _key(String owner) => 'product_usage.withdrawal_pending.$owner';

  @override
  Future<bool> pending(String owner) async =>
      await preferences.getBool(_key(owner)) ?? false;

  @override
  Future<void> mark(String owner) => preferences.setBool(_key(owner), true);

  @override
  Future<void> clear(String owner) => preferences.remove(_key(owner));

  String _instanceKey(String owner) => 'product_usage.instance.$owner';

  @override
  Future<String?> readInstance(String owner) => preferences.getString(_instanceKey(owner));

  @override
  Future<void> saveInstance(String owner, String value) =>
      preferences.setString(_instanceKey(owner), value);

  @override
  Future<void> clearInstance(String owner) => preferences.remove(_instanceKey(owner));
}

class UsageNotice {
  const UsageNotice._(this.version, this.hash, this.text);
  final String version, hash, text;

  static UsageNotice? fromStatus(Object? raw) {
    if (raw is! Map || raw['available'] != true) return null;
    final version = raw['notice_version'];
    final hash = raw['notice_hash'];
    final text = raw['notice_content'];
    if (version is! String || version.trim().isEmpty ||
        hash is! String || text is! String || text.trim().isEmpty ||
        sha256.convert(utf8.encode(text)).toString() != hash) {
      return null;
    }
    return UsageNotice._(version, hash, text);
  }
}

/// Per authenticated account. No event IDs, arbitrary attributes or clinical
/// data. Offline daily presence is held only in memory (bounded by the enum);
/// never replay a prior UTC day's event as present-day activity.
class ProductUsageService {
  ProductUsageService({
    required UsageRpc rpc,
    required this.platform,
    required String? Function() accountId,
    required UsageWithdrawalStore withdrawalStore,
    DateTime Function()? now,
    this.publicNoticeOnly = false,
    this.featureQaEnabled = false,
  }) : _rpc = rpc, _accountId = accountId, _owner = accountId(),
       _withdrawals = withdrawalStore, _now = now ?? DateTime.now;

  factory ProductUsageService.supabase(
    SupabaseClient client,
    UsagePlatform platform, {
    bool publicNoticeOnly = false,
    bool featureQaEnabled = false,
  }) =>
      ProductUsageService(
        rpc: (name, params) async => await client.rpc(name, params: params),
        platform: platform,
        publicNoticeOnly: publicNoticeOnly,
        featureQaEnabled: featureQaEnabled,
        withdrawalStore: PreferencesUsageWithdrawalStore(SharedPreferencesAsync()),
        accountId: () => client.auth.currentUser?.id,
      );

  final UsageWithdrawalStore _withdrawals;
  final UsageRpc _rpc;
  final String? Function() _accountId;
  final String? _owner;
  final DateTime Function() _now;
  final UsagePlatform platform;
  final bool publicNoticeOnly;
  final bool featureQaEnabled;
  final Set<UsageModule> _pending = {};
  final Set<UsageModule> _sent = {};
  final Set<UsageFeature> _featuresSent = {};
  DateTime? _day;
  DateTime? _backgroundSince;
  DateTime? _pendingSessionDay;
  String? _session;
  bool _sessionSent = false;
  String? _instance;
  bool _instanceSent = false;
  bool _foreground = false;
  UsageNotice? _notice;
  bool _granted = false;
  bool _withdrawalPending = false;
  bool _disposed = false;
  int _epoch = 0;
  Future<void> _tail = Future<void>.value();

  bool get _valid => !_disposed && _owner != null && _accountId() == _owner;
  bool get granted => _valid && _granted && !_withdrawalPending;
  bool get withdrawalPending => _withdrawalPending;
  UsageNotice? get notice => _valid ? _notice : null;

  Future<bool> _serialize(Future<bool> Function() action) {
    final next = _tail.then((_) => action());
    _tail = next.then<void>((_) {}, onError: (Object e, StackTrace s) {});
    return next;
  }

  void _purgeLocal() {
    _granted = false;
    _instance = null;
    _instanceSent = false;
    _session = null;
    _sessionSent = false;
    _pendingSessionDay = null;
    _backgroundSince = null;
    _foreground = false;
    _pending.clear();
    _sent.clear();
    _featuresSent.clear();
  }

  void _rollDay() {
    final utc = _now().toUtc();
    final day = DateTime.utc(utc.year, utc.month, utc.day);
    if (_day != day) {
      _day = day;
      _pending.clear();
      _sent.clear();
      _featuresSent.clear();
    }
  }

  Future<bool> _restorePending() async {
    if (!_valid) return false;
    try {
      if (await _withdrawals.pending(_owner!)) {
        _withdrawalPending = true;
        _purgeLocal();
      }
      return _valid;
    } catch (_) {
      _purgeLocal();
      return false;
    }
  }

  Future<bool> refresh() => _serialize(_refresh);

  Future<bool> _refresh() async {
    final epoch = _epoch;
    _granted = false;
    if (!await _restorePending() || epoch != _epoch) return false;
    if (_withdrawalPending) {
      await _syncWithdrawal();
      return false;
    }
    try {
      final status = await _rpc('product_usage_status', {});
      if (!_valid || epoch != _epoch || _withdrawalPending) return false;
      final candidate = UsageNotice.fromStatus(status);
      // Public beta must never accept a synthetic QA or unrelated privacy notice.
      final next = publicNoticeOnly &&
              candidate?.version.startsWith('beta-analytics-') != true
          ? null
          : candidate;
      if (next == null || _notice?.hash != next.hash ||
          _notice?.version != next.version) {
        _purgeLocal();
      }
      _notice = next;
      _granted = next != null && status is Map && status['granted'] == true;
      if (!_granted) _purgeLocal();
      return granted;
    } catch (_) {
      _granted = false;
      return false;
    }
  }

  /// Explicit choice tied to the exact verified notice displayed by the UI.
  Future<bool> accept({required String version, required String hash}) {
    final epoch = _epoch;
    return _serialize(() async {
      if (!await _restorePending() || _withdrawalPending || epoch != _epoch ||
          _notice?.version != version || _notice?.hash != hash) {
        return false;
      }
      _granted = false;
      try {
        final result = await _rpc('product_usage_set_consent', {
          'p_granted': true,
          'p_notice_version': version,
          'p_notice_hash': hash,
        });
        if (_valid && epoch == _epoch && !_withdrawalPending) {
          _granted = result == true;
        }
      } catch (_) {
        _granted = false;
      }
      return granted;
    });
  }

  /// Local capture stops synchronously before any awaited operation. A
  /// durable marker survives process restart; it is removed only after
  /// the server confirms refusal and deletion. A failed storage write is
  /// surfaced, never silently represented as a completed withdrawal.
  Future<bool> withdraw() {
    if (!_valid) return Future.value(false);
    ++_epoch;
    _withdrawalPending = true;
    _purgeLocal();
    final persisted = _persistWithdrawal();
    return _serialize(() async {
      final saved = await persisted;
      final synced = await _syncWithdrawal();
      return saved && synced;
    });
  }

  Future<bool> _persistWithdrawal() async {
    try {
      await _withdrawals.mark(_owner!);
      final instances = _withdrawals is UsageInstanceStore
          ? _withdrawals as UsageInstanceStore : null;
      if (instances != null) {
        await instances.clearInstance(_owner);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _syncWithdrawal() async {
    if (!_valid) return false;
    try {
      final result = await _rpc('product_usage_set_consent', {
        'p_granted': false,
        'p_notice_version': null,
        'p_notice_hash': null,
      });
      if (!_valid || result != false) return false;
      final instances = _withdrawals is UsageInstanceStore
          ? _withdrawals as UsageInstanceStore : null;
      if (instances != null) {
        await instances.clearInstance(_owner!);
      }
      await _withdrawals.clear(_owner!);
      if (!_valid) return false;
      _withdrawalPending = false;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> record(UsageModule module) {
    if (!granted) return Future.value(false);
    final epoch = _epoch;
    return _serialize(() async {
      if (!granted || epoch != _epoch) return false;
      _rollDay();
      if (_sent.contains(module)) return true;
      _pending.add(module);
      for (final next in _pending.toList()) {
        if (!granted || epoch != _epoch) return false;
        try {
          final result = await _rpc('product_usage_record', {
            'p_module': next.wire,
            'p_platform': platform.name,
          });
          if (!granted || epoch != _epoch) return false;
          if (result != true) {
            _purgeLocal();
            return false;
          }
          _pending.remove(next);
          _sent.add(next);
        } catch (_) {
          // One pending entry per enum value, no persisted event history.
          // Retry only after a later foreground record.
          return false;
        }
      }
      return _sent.contains(module);
    });
  }

  /// Begin only while authorized against the explicit QA notice. Completion
  /// takes no arguments; an older server or missing QA grant never disrupts
  /// ordinary module telemetry or the clinical operation.
  void Function()? beginFeature(UsageFeature feature) {
    final startNotice = _notice;
    if (!featureQaEnabled || publicNoticeOnly ||
        !granted || startNotice == null ||
        !startNotice.version.startsWith('qa-telemetry-')) {
      return null;
    }
    final epoch = _epoch;
    bool completed = false;
    bool stillAllowed() => granted && epoch == _epoch &&
        _notice?.version == startNotice.version &&
        _notice?.hash == startNotice.hash;
    return () {
      if (completed || !stillAllowed()) return;
      completed = true;
      unawaited(_serialize(() async {
        if (!stillAllowed()) return false;
        _rollDay();
        if (_featuresSent.contains(feature)) return true;
        try {
          final result = await _rpc('product_usage_record_feature', {
            'p_feature': feature.wire,
            'p_platform': platform.name,
          });
          if (!stillAllowed() || result != true) return false;
          _featuresSent.add(feature);
          return true;
        } catch (_) {
          // No retry queue or content retention for optional feature results.
          return false;
        }
      }));
    };
  }

  /// Exactly one terminal outcome per explicit attempt. Discard the callback
  /// on cancellation or stale input. Neither callback receives clinical data.
  void Function(UsageCalculationOutcome)? beginCalculation() {
    final result = beginFeature(UsageFeature.calculationResult);
    final blocked = beginFeature(UsageFeature.calculationBlocked);
    if (result == null || blocked == null) return null;
    bool completed = false;
    return (outcome) {
      if (completed) return;
      completed = true;
      switch (outcome) {
        case UsageCalculationOutcome.result:
          result();
        case UsageCalculationOutcome.blocked:
          blocked();
      }
    };
  }

  static String _uuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2,'0')).join();
    return '${hex.substring(0,8)}-${hex.substring(8,12)}-${hex.substring(12,16)}-${hex.substring(16,20)}-${hex.substring(20)}';
  }

  DateTime _utcDay(DateTime value) {
    final utc = value.toUtc();
    return DateTime.utc(utc.year, utc.month, utc.day);
  }

  /// Only called on real foreground activation of the signed-in shell.
  /// Instance IDs are generated only after opt-in; browser instances are
  /// never called installations. Cold starts and resumes after >=30 min
  /// create a session, not an estimate of duration.
  Future<bool> foreground() async {
    if (!granted) return false;
    final epoch = _epoch;
    final now = _now().toUtc();
    final today = _utcDay(now);
    final gap = _backgroundSince == null ? null : now.difference(_backgroundSince!);
    if (_session == null || gap != null && gap >= const Duration(minutes: 30) ||
        !_sessionSent && _pendingSessionDay != today) {
      try {
        _session = _uuid();
      } catch (_) {
        return false;
      }
      _sessionSent = false;
      _pendingSessionDay = today;
    }
    _foreground = true;
    _backgroundSince = null;
    final daily = await record(UsageModule.appOpen);
    return _serialize(() async {
      if (!granted || epoch != _epoch || !_foreground) return false;
      final instances = _withdrawals is UsageInstanceStore
          ? _withdrawals as UsageInstanceStore : null;
      if (instances == null) return daily;
      try {
        if (_instance == null) {
          _instance = await instances.readInstance(_owner!);
          if (!granted || epoch != _epoch || !_foreground) return false;
          if (_instance == null) {
            final generated = _uuid();
            await instances.saveInstance(_owner, generated);
            if (!granted || epoch != _epoch) {
              await instances.clearInstance(_owner);
              return false;
            }
            _instance = generated;
          }
        }
        final instance = _instance!;
        if (!_instanceSent) {
          final result = await _rpc('product_usage_record_lifecycle', {
            'p_kind': 'first_open',
            'p_platform': platform.name,
            'p_instance': instance,
            'p_session': null,
            'p_event': instance,
          });
          if (!granted || epoch != _epoch || !_foreground || result != true) return false;
          _instanceSent = true;
        }
        if (!_sessionSent) {
          final session = _session!;
          final result = await _rpc('product_usage_record_lifecycle', {
            'p_kind': 'session_start',
            'p_platform': platform.name,
            'p_instance': instance,
            'p_session': session,
            'p_event': session,
          });
          if (!granted || epoch != _epoch || !_foreground || result != true) return false;
          _sessionSent = true;
        }
        return daily && _sessionSent;
      } catch (_) {
        return false;
      }
    });
  }

  void background() {
    if (!_foreground) return;
    _foreground = false;
    _backgroundSince = _now().toUtc();
  }

  void dispose() {
    ++_epoch;
    _purgeLocal();
    _notice = null;
    _disposed = true;
  }
}
