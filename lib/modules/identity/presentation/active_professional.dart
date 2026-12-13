import 'package:flutter/material.dart';
import '../../auth/domain/clinic_membership.dart';
import '../../auth/domain/personal_profile_repository.dart';

/// Reads the signed-in person's own profile, never a guessed team member.
class ActiveProfessional extends StatefulWidget {
  const ActiveProfessional({super.key, required this.member, this.profiles});

  final ClinicMembership member;
  final PersonalProfileRepository? profiles;

  @override
  State<ActiveProfessional> createState() => _ActiveProfessionalState();
}

class _ActiveProfessionalState extends State<ActiveProfessional> {
  late Future<String?> name = load();

  Future<String?> load() async {
    final id = widget.member.userId;
    final profile = await widget.profiles?.read(id);
    return profile?.userId == id ? profile?.displayName.trim() : null;
  }

  @override
  void didUpdateWidget(ActiveProfessional oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.member.userId != widget.member.userId ||
        oldWidget.profiles != widget.profiles) {
      name = load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final role = widget.member.role == ClinicRole.mvz
        ? 'Médico veterinario'
        : widget.member.role.label;
    return FutureBuilder<String?>(
      key: ObjectKey(name),
      future: name,
      builder: (_, snapshot) {
        final person = snapshot.data;
        return Text(
          person == null || person.isEmpty ? role : '$person · $role',
          style: Theme.of(context).textTheme.titleSmall,
        );
      },
    );
  }
}
