import 'dart:async';
import '../data/hospital_draft_store.dart';
import '../domain/hospital_models.dart';

/// Controla el ciclo de vida de borradores cifrados para formularios
/// de hospitalizacion. Maneja carga, guardado con debounce y limpieza.
///
/// Correcciones de concurrencia (segun QA de GPT-6.2 en PR #250):
/// - dispose() dispara el save pendiente (fire-and-forget) en lugar de
///   perder la ultima edicion del usuario al cerrar el formulario.
/// - clear() espera a que termine cualquier save en vuelo antes de
///   eliminar; si no, un save tardio recrearia el borrador tras el envio
///   exitoso, dejando un borrador fantasma que se restauraria al reabrir.
class HospitalCareDraftController {
  HospitalCareDraftController({
    required this.store,
    required this.stay,
    required this.draftType,
  });

  final HospitalDraftStore? store;
  final HospitalStay stay;
  final String draftType;
  Timer? _debounce;
  Future<void>? _pendingSave;
  Map<String, Object?> Function()? _lastSnapshot;
  bool restored = false;

  /// Carga el borrador cifrado. Retorna null si no existe.
  Future<Map<String, Object?>?> load() async {
    final s = store;
    if (s == null) return null;
    try {
      final data = await s.load(stay.patientId, stay.id, draftType);
      if (data != null) restored = true;
      return data;
    } catch (_) {
      return null;
    }
  }

  /// Programa guardado con debounce de 2 segundos.
  void scheduleSave(Map<String, Object?> Function() snapshot) {
    final s = store;
    if (s == null) return;
    _lastSnapshot = snapshot;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () {
      _pendingSave = _doSave(snapshot);
    });
  }

  Future<void> _doSave(Map<String, Object?> Function() snapshot) async {
    final s = store;
    if (s == null) return;
    try {
      await s.save(stay.patientId, stay.id, draftType, snapshot());
    } catch (_) {
      // El guardado de borrador es best-effort.
    } finally {
      _pendingSave = null;
    }
  }

  /// Elimina el borrador tras envio exitoso.
  ///
  /// Espera a que termine cualquier save en vuelo antes de eliminar,
  /// para evitar que un save tardio recre el borrador despues del remove.
  Future<void> clear() async {
    final s = store;
    if (s == null) return;
    _debounce?.cancel();
    _debounce = null;
    final pending = _pendingSave;
    if (pending != null) {
      await pending;
    }
    _pendingSave = null;
    try {
      await s.remove(stay.patientId, stay.id, draftType);
    } catch (_) {
      // La limpieza es best-effort.
    }
  }

  /// Libera recursos. Si hay un debounce pendiente, dispara el save
  /// (fire-and-forget) para no perder la ultima edicion del usuario.
  ///
  /// Como dispose() es sincrono, no puede await el save; el Future
  /// queda en vuelo y se completa despues. El caller no debe asumir
  /// que el dato esta persistido al retornar dispose().
  void dispose() {
    if (_debounce?.isActive ?? false) {
      final snap = _lastSnapshot;
      final s = store;
      _debounce!.cancel();
      if (s != null && snap != null) {
        _pendingSave = _doSave(snap);
      }
    } else {
      _debounce?.cancel();
    }
    _debounce = null;
    _lastSnapshot = null;
  }
}
