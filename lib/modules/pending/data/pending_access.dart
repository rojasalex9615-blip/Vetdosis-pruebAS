import '../../auth/domain/clinic_membership.dart';
import '../../auth/presentation/auth_view_model.dart';

/// Revalidates the original cached membership, including its expiry, before
/// reading local state. It does not grant a module or extend offline access.
class PendingAccess {
  PendingAccess(this.auth) : member = auth.active;
  final AuthViewModel auth;
  final ClinicMembership? member;

  bool get current {
    final expected = member;
    final active = auth.active;
    return expected != null &&
        auth.repository.userId == expected.userId &&
        active?.userId == expected.userId &&
        active?.clinicId == expected.clinicId &&
        active?.role == expected.role &&
        active?.workspaceKind == expected.workspaceKind;
  }

  Future<Duration> verify() async {
    if (!current) throw StateError('Access changed');
    final access = await auth.cache?.readAccess(member!.userId);
    if (!current ||
        access == null ||
        access.userId != member!.userId ||
        !access.validAt(auth.now(), const Duration(hours: 24)) ||
        !access.members.any(
          (row) =>
              row.userId == member!.userId &&
              row.clinicId == member!.clinicId &&
              row.role == member!.role &&
              row.workspaceKind == member!.workspaceKind,
        )) {
      throw StateError('Cached membership unavailable');
    }
    return access.verifiedAt
        .add(const Duration(hours: 24))
        .difference(auth.now().toUtc());
  }
}
