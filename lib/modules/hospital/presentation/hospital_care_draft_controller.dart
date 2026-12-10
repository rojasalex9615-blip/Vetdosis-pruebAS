import 'dart:async';
import '../data/hospital_draft_store.dart';
import '../domain/hospital_models.dart';

/// Controla el ciclo de vida de borradores cifrados para formularios
/// de hospitalizacion. Maneja carga, guardado con debounce y limpieza.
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
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), () async {
      try {
        await s.save(stay.patientId, stay.id, draftType, snapshot());
      } catch (_) {}
    });
  }

  /// Elimina el borrador tras envio exitoso.
  Future<void> clear() async {
    final s = store;
    if (s == null) return;
    _debounce?.cancel();
    try {
      await s.remove(stay.patientId, stay.id, draftType);
    } catch (_) {}
  }

  void dispose() {
    _debounce?.cancel();
  }
}
