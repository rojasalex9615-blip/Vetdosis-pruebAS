import 'dart:async';
import 'dart:convert';
import '../data/hospital_draft_store.dart';
import '../domain/hospital_models.dart';

/// Continues GLM #250's controller contract. One serialized chain handles
/// writes, flush and confirmation cleanup; no late save can resurrect a draft.
class HospitalCareDraftController {
  HospitalCareDraftController({
    required this.store,
    required this.stay,
    required this.draftType,
    this.isCurrent,
    this.onError,
  });
  final HospitalDraftStore? store;
  final HospitalStay stay;
  final String draftType;
  final bool Function()? isCurrent;
  final void Function()? onError;
  Timer? _debounce;
  Future<void> _tail = Future.value();
  Map<String, Object?>? _last;
  bool restored = false, _closed = false, _completed = false;

  bool get current => isCurrent?.call() ?? true;
  Map<String, Object?> copy(Map<String, Object?> data) =>
      Map<String, Object?>.from(jsonDecode(jsonEncode(data)) as Map);

  Future<void> _serialize(Future<void> Function() action) {
    final next = _tail.then((_) => action());
    _tail = next.catchError((Object _) {});
    return next;
  }

  Future<Map<String, Object?>?> load() async {
    if (store == null) return null;
    if (!current) throw StateError('Context changed');
    final data = await store!.load(stay.patientId, stay.id, draftType);
    if (!current || _closed) throw StateError('Context changed');
    restored = data != null;
    return data;
  }

  void scheduleSave(Map<String, Object?> Function() snapshot) {
    if (store == null || _closed || _completed || !current) return;
    // Capture before debounce/dispose, including mutable lists and controllers.
    _last = copy(snapshot());
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () {
      _debounce = null;
      unawaited(
        flush().catchError((Object _) {
          onError?.call();
        }),
      );
    });
  }

  Future<void> persistNow(Map<String, Object?> snapshot) {
    if (_closed || _completed || !current) {
      return Future.error(StateError('Context changed'));
    }
    _debounce?.cancel();
    _debounce = null;
    _last = copy(snapshot);
    return flush();
  }

  Future<void> flush() {
    _debounce?.cancel();
    _debounce = null;
    final data = _last == null ? null : copy(_last!);
    if (store == null || data == null || _completed) return _tail;
    return _serialize(() async {
      if (!current) throw StateError('Context changed');
      await store!.save(stay.patientId, stay.id, draftType, data);
    });
  }

  /// Called only after a positive server acknowledgement. The receipt remains
  /// encrypted if deletion fails, and the pending projection excludes it.
  Future<void> confirm(Map<String, Object?> snapshot) {
    _completed = true;
    _last = null;
    _debounce?.cancel();
    _debounce = null;
    final receipt = copy({...snapshot, 'confirmed': true});
    return _serialize(() async {
      if (store == null) return;
      if (!current) throw StateError('Context changed');
      await store!.save(stay.patientId, stay.id, draftType, receipt);
      await store!.remove(stay.patientId, stay.id, draftType);
    });
  }

  Future<void> clear() {
    _completed = true;
    _last = null;
    _debounce?.cancel();
    _debounce = null;
    return _serialize(() async {
      if (store != null && current) {
        await store!.remove(stay.patientId, stay.id, draftType);
      }
    });
  }

  void dispose() {
    // A normal exit explicitly awaits flush; this is a fallback for forced pop.
    if (_debounce?.isActive == true && !_completed) {
      unawaited(
        flush().catchError((Object _) {
          onError?.call();
        }),
      );
    }
    _debounce?.cancel();
    _closed = true;
  }
}
