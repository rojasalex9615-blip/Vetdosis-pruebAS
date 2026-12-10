import '../../offline/data/clinical_draft_store.dart';
import '../../auth/domain/clinic_membership.dart';

/// Guarda y recupera borradores de hospitalizacion cifrados localmente.
///
/// Usa [ClinicalDraftStore] (AES-GCM + Sembast) con un scope de 5 valores:
/// [userId, clinicId, patientId, stayId, draftType]. Los borradores sobreviven
/// cierres de app y perdida de conexion; se eliminan tras confirmar el envio.
class HospitalDraftStore {
  HospitalDraftStore(this.store, this.member);
  final ClinicalDraftStore store;
  final ClinicMembership member;

  List<String> _scope(String patientId, String stayId, String draftType) {
    if (!ClinicalDraftStore.hospitalDraftTypes.contains(draftType)) {
      throw ArgumentError('Unsupported hospital draft type');
    }
    return [member.userId, member.clinicId, patientId, stayId, draftType];
  }

  Future<List<Map<String, Object?>>> pending() =>
      store.pendingHospitalDrafts(member.userId, member.clinicId);

  /// Guarda un borrador cifrado.
  ///
  /// [patientId] y [stayId] identifican al paciente y estancia.
  /// [draftType] distingue formularios: 'care', 'discharge', 'weight'.
  /// [data] es el contenido a cifrar (Map serializable).
  Future<void> save(
    String patientId,
    String stayId,
    String draftType,
    Map<String, Object?> data,
  ) => store.save(_scope(patientId, stayId, draftType), data);

  /// Carga un borrador cifrado. Retorna null si no existe.
  Future<Map<String, Object?>?> load(
    String patientId,
    String stayId,
    String draftType,
  ) => store.load(_scope(patientId, stayId, draftType));

  /// Elimina un borrador tras confirmar el envio al servidor.
  Future<void> remove(String patientId, String stayId, String draftType) =>
      store.remove(_scope(patientId, stayId, draftType));
}
