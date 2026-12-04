import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/domain/clinic_membership.dart';
import '../domain/hospital_models.dart';

/// The RPC is the authority for membership, active stay and write permissions.
/// This client also rejects a stale local session or a response for another stay.
class SupabaseHospitalMonitoringRepository {
  SupabaseHospitalMonitoringRepository(this.client);

  final SupabaseClient client;

  void _checkSession(ClinicMembership member, HospitalStay stay, String actor) {
    if (member.clinicId != stay.clinicId ||
        member.userId != actor ||
        client.auth.currentUser?.id != actor) {
      throw StateError('hospital_monitoring_context_changed');
    }
  }

  Future<List<Map<String, dynamic>>> rows(
    ClinicMembership member,
    HospitalStay stay,
  ) async {
    final actor = client.auth.currentUser?.id;
    if (actor == null) throw StateError('session_required');
    _checkSession(member, stay, actor);
    final result = <Map<String, dynamic>>[];
    for (var offset = 0;; offset += 100) {
      final raw = await client.rpc('hospital_monitoring_list', params: {
        'p_clinic': member.clinicId,
        'p_stay': stay.id,
        'p_limit': 100,
        'p_offset': offset,
      });
      _checkSession(member, stay, actor);
      if (raw is! Map) throw const FormatException('Bitácora desconocida.');
      final page = Map<String, dynamic>.from(raw);
      if (page['schema_version'] != 1 ||
          page['clinic_id'] != member.clinicId ||
          page['stay_id'] != stay.id ||
          page['patient_id'] != stay.patientId ||
          page['records'] is! List ||
          page['has_more'] is! bool) {
        throw const FormatException('Bitácora fuera de alcance.');
      }
      final records = (page['records'] as List).map((row) {
        if (row is! Map) {
          throw const FormatException('Registro de monitorización inválido.');
        }
        final record = Map<String, dynamic>.from(row);
        if (record['id'] is! String ||
            record['kind'] is! String ||
            record['code'] is! String ||
            record['actor_id'] is! String ||
            record['observed_at'] is! String ||
            record['created_at'] is! String ||
            DateTime.tryParse(record['observed_at'] as String) == null ||
            DateTime.tryParse(record['created_at'] as String) == null) {
          throw const FormatException('Registro de monitorización incompleto.');
        }
        return record;
      }).toList();
      result.addAll(records);
      if (page['has_more'] != true) return result;
      if (records.isEmpty) {
        throw const FormatException('Paginación de monitorización inválida.');
      }
    }
  }

  Future<void> append(
    ClinicMembership member,
    HospitalStay stay,
    Map<String, dynamic> payload,
    String operationId,
  ) async {
    final actor = client.auth.currentUser?.id;
    if (actor == null) throw StateError('session_required');
    _checkSession(member, stay, actor);
    if (operationId.isEmpty) throw const FormatException('Operación requerida.');
    final result = await client.rpc('hospital_monitoring_append', params: {
      'p_clinic': member.clinicId,
      'p_stay': stay.id,
      'p_patient': stay.patientId,
      'p_data': payload,
      'p_operation': operationId,
    });
    _checkSession(member, stay, actor);
    if (result is! String || result.isEmpty) {
      throw const FormatException('Recibo de monitorización inválido.');
    }
  }
}
