import '../../../vet_ui/record_typography.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../core/widgets/decision_dialog.dart';
import '../../../core/widgets/glass_surface.dart';
import 'team_duty_screen.dart';
import '../domain/personal_profile.dart';
import '../domain/personal_profile_repository.dart';
import 'profile_screen.dart';
import '../../../vet_ui/vet_icons.dart';
import 'package:flutter/material.dart';
import '../domain/auth_repository.dart';
import '../domain/clinic_membership.dart';
import 'auth_view_model.dart';

class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key, required this.model, required this.clinic});
  final AuthViewModel model;
  final ClinicMembership clinic;
  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  Map<String, dynamic>? snapshot;
  List<PersonalProfile> profiles = const [];
  String? error;
  bool busy = false;
  TeamRepository get repository => widget.model.repository as TeamRepository;
  bool get allowed =>
      !widget.model.offline &&
      widget.model.memberships.any(
        (m) =>
            m.clinicId == widget.clinic.clinicId &&
            m.role == ClinicRole.admin &&
            !m.isPersonal,
      );
  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    if (!allowed || busy) return;
    setState(() {
      busy = true;
      error = null;
      snapshot = null;
    });
    try {
      final result = await repository.team(widget.clinic.clinicId);
      List<PersonalProfile> team = const [];
      if (repository is PersonalProfileRepository) {
        try {
          team = await (repository as PersonalProfileRepository).teamProfiles(
            widget.clinic.clinicId,
          );
        } catch (_) {
          team = const [];
        }
      }
      if (mounted && allowed) {
        setState(() {
          snapshot = result;
          profiles = team;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'No se pudo consultar el equipo. Actualiza tus permisos y revisa la conexión.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> change(String title, Future<void> Function() action) async {
    if (!allowed || busy) return;
    final confirmed = await showGlassDialog<bool>(
      context: context,
      builder: (context) => DecisionDialog(
        accept: 'Confirmar',
        title: Text(title),
        content: const Text(
          'El cambio afecta el acceso a esta clínica. Quedará registrado en la bitácora.',
        ),
      ),
    );
    if (confirmed != true || !mounted || !allowed || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      await widget.model.refresh();
    } catch (e) {
      if (mounted) {
        setState(() {
          snapshot = null;
          error = e.toString().contains('last_admin_required')
              ? 'La clínica debe conservar al menos un administrador. Asigna otro antes de continuar.'
              : 'No se completó el cambio. Actualiza el equipo y revisa tus permisos.';
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
    if (mounted && error == null && allowed) await load();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.model,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Equipo e invitaciones')),
      body: !allowed
          ? const Center(
              child: Text(
                'Actualiza el acceso. Esta gestión requiere un administrador conectado.',
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  widget.clinic.clinicName,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text(
                  'El rol de acceso no acredita la habilitación profesional para actos reservados.',
                ),
                OutlinedButton(
                  onPressed: busy ? null : load,
                  child: const Text('Actualizar equipo'),
                ),
                if (busy) const LinearProgressIndicator(),
                if (error != null) Text(error!),
                if (widget.model.repository is TeamDutyRepository)
                  OutlinedButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => TeamDutyScreen(
                          model: widget.model,
                          clinic: widget.clinic,
                        ),
                      ),
                    ),
                    child: const Text('Horarios, faltas y coberturas'),
                  ),
                if (profiles.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.only(top: 20, bottom: 12),
                    child: VetSectionHeader(
                      title: 'Cumpleaños',
                      icon: VetIcons.calendar,
                      accent: Color(0xffea779c),
                    ),
                  ),
                  Builder(
                    builder: (context) {
                      final today = DateTime.now();
                      final upcoming = upcomingBirthdays(
                        profiles,
                        today: today,
                        days: 30,
                      );
                      if (upcoming.isEmpty) {
                        return const Text(
                          'Sin cumpleaños en los próximos 30 días.',
                        );
                      }
                      return Column(
                        children: [
                          for (final profile in upcoming)
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                profile.celebratesOn(today)
                                    ? VetIcons.calendarCheck
                                    : VetIcons.calendar,
                              ),
                              title: Text(
                                profile.displayName.isEmpty
                                    ? 'Sin nombre'
                                    : profile.displayName,
                                style: context.recordTitle,
                              ),
                              subtitle: Text(
                                profile.celebratesOn(today)
                                    ? 'Hoy'
                                    : '${profile.birthday!.day.toString().padLeft(2, '0')}/'
                                          '${profile.birthday!.month.toString().padLeft(2, '0')}',
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
                if (profiles.isNotEmpty) ...[
                  const Padding(
                    padding: EdgeInsets.only(top: 20, bottom: 12),
                    child: VetSectionHeader(
                      title: 'Perfiles del equipo',
                      icon: VetIcons.userCircle,
                      accent: Color(0xff52a8db),
                    ),
                  ),
                  for (final profile in profiles)
                    VetCard(
                      padding: EdgeInsets.zero,
                      frosted: true,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundImage: profile.photoUrl == null
                              ? null
                              : NetworkImage(profile.photoUrl!),
                          child: profile.photoUrl == null
                              ? const Icon(VetIcons.userCircle)
                              : null,
                        ),
                        title: Text(
                          profile.displayName.isEmpty
                              ? 'Sin nombre'
                              : profile.displayName,
                          style: context.recordTitle,
                        ),
                        subtitle: const Text('Ver perfil'),
                        trailing: const Icon(VetIcons.chevronRight, size: 18),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                PersonalProfileViewScreen(profile: profile),
                          ),
                        ),
                      ),
                    ),
                ],
                const Padding(
                  padding: EdgeInsets.only(top: 20, bottom: 12),
                  child: VetSectionHeader(
                    title: 'Integrantes',
                    icon: VetIcons.usersGroup,
                    accent: Color(0xff917ce3),
                  ),
                ),
                for (final m in snapshot?['members'] as List? ?? [])
                  VetCard(
                    padding: EdgeInsets.zero,
                    frosted: true,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            m['email'] ?? m['user_id'],
                            style: context.recordTitle,
                          ),
                          if (m['user_id'] == widget.model.repository.userId)
                            Text('Tu cuenta', style: context.recordNote),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<ClinicRole>(
                            key: ValueKey('${m['user_id']}-${m['role']}'),
                            initialValue: ClinicRole.parse(m['role']),
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Rol en la clínica',
                            ),
                            items: [
                              for (final r in ClinicRole.values)
                                DropdownMenuItem(
                                  value: r,
                                  child: Text(r.label),
                                ),
                            ],
                            onChanged: busy
                                ? null
                                : (role) async {
                                    if (role == null ||
                                        role.name == m['role']) {
                                      return;
                                    }
                                    await change(
                                      'Cambiar rol a ${role.label}',
                                      () => repository.setMemberRole(
                                        widget.clinic.clinicId,
                                        m['user_id'],
                                        role,
                                      ),
                                    );
                                    // Restore the authoritative selection after a cancelled confirmation.
                                    if (mounted && allowed && error == null) {
                                      await load();
                                    }
                                  },
                          ),
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => change(
                                    'Dar de baja a ${m['email'] ?? 'esta persona'}',
                                    () => repository.removeMember(
                                      widget.clinic.clinicId,
                                      m['user_id'],
                                    ),
                                  ),
                            child: const Text('Dar de baja de esta clínica'),
                          ),
                        ],
                      ),
                    ),
                  ),
                const Padding(
                  padding: EdgeInsets.only(top: 20, bottom: 12),
                  child: VetSectionHeader(
                    title: 'Invitaciones',
                    icon: VetIcons.mail,
                    accent: Color(0xff24b7af),
                  ),
                ),
                for (final i in snapshot?['invitations'] as List? ?? [])
                  VetCard(
                    frosted: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(i['email'], style: context.recordTitle),
                        Text(
                          '${ClinicRole.parse(i['role']).label} · ${invitationState(i)}',
                        ),
                        if (invitationState(i) == 'Pendiente')
                          TextButton(
                            onPressed: busy
                                ? null
                                : () => change(
                                    'Revocar invitación',
                                    () => repository.revokeInvitation(i['id']),
                                  ),
                            child: const Text('Revocar'),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
    ),
  );
}

String invitationState(Map<dynamic, dynamic> invitation) {
  if (invitation['accepted_at'] != null) return 'Aceptada';
  if (invitation['revoked_at'] != null) return 'Revocada';
  final expiry = DateTime.tryParse('${invitation['expires_at']}');
  if (expiry == null || !expiry.isAfter(DateTime.now().toUtc())) {
    return 'Vencida';
  }
  return 'Pendiente';
}
