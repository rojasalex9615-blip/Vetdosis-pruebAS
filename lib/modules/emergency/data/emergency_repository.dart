import 'package:supabase_flutter/supabase_flutter.dart';

class EmergencyRepository {
  EmergencyRepository(this.client);
  final SupabaseClient client;

  Future<List<Map<String, dynamic>>> events(String caseId, {int offset = 0}) async =>
      (await client.rpc('emergency_events_list', params: {
        'p_case': caseId, 'p_offset': offset,
      }) as List).map((row) => Map<String, dynamic>.from(row as Map)).toList();

  Future<String> append({
    required String caseId,
    required String episodeId,
    required String kind,
    required DateTime observedAt,
    required Map<String, dynamic> payload,
    required String operationId,
  }) async => await client.rpc('emergency_event_append', params: {
    'p_case': caseId, 'p_episode': episodeId, 'p_kind': kind,
    'p_observed': observedAt.toUtc().toIso8601String(),
    'p_payload': payload, 'p_operation': operationId,
  }) as String;
}
