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
      ClinicRole.values.where((value) => value.name == role).firstOrNull?.label ??
      'Integrante';
  return '$label · $code';
}
