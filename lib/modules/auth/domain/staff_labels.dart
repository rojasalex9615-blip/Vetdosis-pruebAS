import 'clinic_membership.dart';

String staffLabel(
  String userId,
  Iterable<Map<String, dynamic>> people, {
  String? role,
}) {
  final name = people
      .where((p) => p['user_id'] == userId)
      .firstOrNull?['display_name'];
  if (name is String && name.trim().isNotEmpty) return name.trim();
  final code = userId.length > 8 ? userId.substring(0, 8) : userId;
  // Operations exposes the generic role 'member' to avoid disclosing roles.
  // Labels are presentation only: do not parse them as authorization roles.
  final label =
      ClinicRole.values
          .where((value) => value.name == role)
          .firstOrNull
          ?.label ??
      'Integrante';
  return '$label · $code';
}

/// A missing display name must not erase a valid clinic assignment or expose
/// an internal identifier. Both sources are scoped to the current clinic.
String appointmentResponsibleLabel(
  String? id,
  Iterable<Map<String, dynamic>> members,
  Iterable<Map<String, dynamic>> people,
) {
  if (id == null || id.trim().isEmpty) return 'Sin asignar';
  if (!members.any((member) => member['user_id'] == id)) {
    return 'Integrante no disponible';
  }
  final name = people
      .where((p) => p['user_id'] == id)
      .firstOrNull?['display_name'];
  return name is String && name.trim().isNotEmpty
      ? name.trim()
      : 'Integrante del equipo';
}
