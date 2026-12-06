import 'dart:async';
import 'package:flutter/material.dart';
import '../../auth/domain/clinic_membership.dart';
import '../../auth/presentation/auth_view_model.dart';
import '../../offline/data/clinical_draft_store.dart';
import '../../offline/data/local_database.dart';
import '../../offline/domain/offline_models.dart';

class ResuscitationRecoveryScreen extends StatefulWidget {
  const ResuscitationRecoveryScreen({super.key, required this.auth, this.store});
  final AuthViewModel auth;
  final ClinicalDraftStore? store;

  @override
  State<ResuscitationRecoveryScreen> createState() =>
      _ResuscitationRecoveryScreenState();
}

class _ResuscitationRecoveryScreenState extends State<ResuscitationRecoveryScreen>
    with WidgetsBindingObserver {
  List<Map<String, Object?>> drafts = [];
  String status = 'Verificando acceso local…';
  int revision = 0;
  Timer? accessDeadline;

  @override
  void initState() {
    super.initState();
    widget.auth.addListener(refresh);
    WidgetsBinding.instance.addObserver(this);
    refresh();
  }

  @override
  void dispose() {
    revision++;
    WidgetsBinding.instance.removeObserver(this);
    accessDeadline?.cancel();
    widget.auth.removeListener(refresh);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh();
    } else {
      revision++;
      if (mounted) {
        setState(() {
          drafts = [];
          status = 'Verificando acceso local…';
        });
      }
    }
  }

  bool allowed(MembershipSnapshot access, ClinicMembership member) =>
      widget.auth.repository.userId == member.userId &&
      widget.auth.active?.userId == member.userId &&
      widget.auth.active?.clinicId == member.clinicId &&
      widget.auth.active?.role == member.role &&
      access.userId == member.userId &&
      access.validAt(widget.auth.now(), const Duration(hours: 24)) &&
      access.members.any((row) => row.clinicId == member.clinicId &&
          row.userId == member.userId && row.role == member.role) &&
      [ClinicRole.admin, ClinicRole.mvz, ClinicRole.auxiliar].contains(member.role);

  Future<void> refresh() async {
    final current = ++revision;
    if (mounted) {
      setState(() {
        drafts = [];
        status = 'Verificando acceso local…';
      });
    }
    final member = widget.auth.active;
    try {
      final access = member == null
          ? null : await widget.auth.cache?.readAccess(member.userId);
      if (member == null || access == null || !allowed(access, member)) {
        throw StateError('Access unavailable');
      }
      accessDeadline?.cancel();
      accessDeadline = Timer(
        access.verifiedAt.add(const Duration(hours: 24)).difference(widget.auth.now()),
        refresh,
      );
      final store = widget.store ?? ClinicalDraftStore(await openOfflineDatabase());
      final recovered = await store.pendingResuscitations(member.userId, member.clinicId);
      if (!mounted || current != revision) return;
      if (!allowed(access, member)) throw StateError('Access changed');
      setState(() {
        drafts = recovered;
        status = recovered.isEmpty
            ? 'No hay registros de RCP pendientes en esta clínica.'
            : 'Borradores locales pendientes. Reconecta y abre el caso clínico para continuar o sincronizar.';
      });
    } catch (_) {
      if (mounted && current == revision) {
        setState(() {
          drafts = [];
          status = 'No se pudo verificar el acceso o recuperar el borrador cifrado. Reconecta y reintenta.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Recuperar registros de RCP')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Text(status),
      TextButton(onPressed: refresh, child: const Text('Reintentar')),
      for (final draft in drafts) ...[
        Text('Paciente · ${draft['patient_id']}'),
        Text('Caso · ${draft['case_id']}'),
        Text('Episodio · ${draft['episode_id']}'),
        for (final event in draft['events'] as List)
          ListTile(
            title: Text((event as Map)['fields']['label']?.toString() ?? 'Evento de RCP'),
            subtitle: Text('${event['fields']['observed_at']} · ${event['fields']['notes'] ?? ''}'),
          ),
      ],
    ]),
  );
}
