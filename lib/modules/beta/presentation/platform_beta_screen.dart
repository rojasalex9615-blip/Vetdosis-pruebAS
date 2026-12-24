import 'dart:async';
import 'platform_catalog_supervisor_screen.dart';
import 'platform_professional_screen.dart';
import 'platform_growth_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../domain/beta_repository.dart';
import '../../../vet_ui/vet_icons.dart';

class PlatformBetaScreen extends StatefulWidget {
  const PlatformBetaScreen({
    super.key,
    required this.repository,
    required this.mfaReady,
    required this.onSignOut,
    required this.onVerified,
  });
  final BetaRepository repository;
  final bool mfaReady;
  final Future<void> Function() onSignOut, onVerified;
  @override
  State<PlatformBetaScreen> createState() => _PlatformBetaScreenState();
}

class _PlatformBetaScreenState extends State<PlatformBetaScreen> {
  final email = TextEditingController(),
      reason = TextEditingController(),
      code = TextEditingController();
  Map<String, dynamic>? data;
  Map<String, dynamic>? growth;
  Map<String, dynamic>? usage;
  BetaMfaSetup? setup;
  bool busy = false;
  String? error;
  int loadRevision = 0;
  @override
  void initState() {
    super.initState();
    if (widget.mfaReady) load();
  }

  @override
  void didUpdateWidget(covariant PlatformBetaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final repositoryChanged = !identical(oldWidget.repository, widget.repository);
    if (repositoryChanged || (oldWidget.mfaReady && !widget.mfaReady)) {
      loadRevision++;
      data = null;
      growth = null;
      usage = null;
      error = null;
    }
    if (widget.mfaReady && (!oldWidget.mfaReady || repositoryChanged)) {
      setup = null;
      code.clear();
      load();
    }
  }

  @override
  void dispose() {
    loadRevision++;
    email.dispose();
    reason.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'No se completó la operación. Revisa 2FA, datos y conexión.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool _currentLoad(int request, BetaRepository repository) =>
      mounted &&
      widget.mfaReady &&
      request == loadRevision &&
      identical(repository, widget.repository);

  Future<void> load() async {
    if (!widget.mfaReady) return;
    final request = ++loadRevision;
    final repository = widget.repository;
    setState(() { growth = null; usage = null; });
    try {
      final value = await repository.administration();
      if (!_currentLoad(request, repository)) return;
      setState(() {
        data = value;
        error = null;
      });
      // Only request optional analytics after the admin list succeeds. Do not
      // await it on the action/refresh path; a stalled metric cannot hold busy.
      if (repository is PlatformGrowthRepository) {
        unawaited(_loadGrowth(request, repository));
      }
      if (repository is PlatformLifecycleRepository) {
        unawaited(_loadUsage(request, repository));
      }
    } catch (_) {
      if (_currentLoad(request, repository)) {
        setState(() {
          data = null;
          growth = null;
      usage = null;
          error =
              'No se pudo consultar la administración. Verifica 2FA y acceso.';
        });
      }
    }
  }

  Future<void> _loadGrowth(int request, BetaRepository repository) async {
    try {
      final result =
          await (repository as PlatformGrowthRepository).platformGrowth();
      if (_currentLoad(request, repository)) {
        setState(() => growth = result);
      }
    } catch (_) {
      // No fallback count and no disruption to existing admin actions.
      // A discarded or unauthorized read never restores data.
      if (_currentLoad(request, repository)) {
        setState(() => growth = null);
      }
    }
  }

  Future<void> _loadUsage(int request, BetaRepository repository) async {
    try {
      final result =
          await (repository as PlatformLifecycleRepository).platformLifecycle();
      if (_currentLoad(request, repository)) {
        setState(() => usage = result);
      }
    } catch (_) {
      if (_currentLoad(request, repository)) {
        setState(() => usage = null);
      }
    }
  }

  Future<void> createInvite() async {
    final result = await widget.repository.invite(email.text.trim(), 24);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Invitación · visible una sola vez'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Válida por 24 horas y ligada al correo indicado. Guarda el código antes de cerrar.',
              ),
              SelectableText(result['token'] as String),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Clipboard.setData(
              ClipboardData(text: result['token'] as String),
            ),
            child: const Text('Copiar código'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
    await load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Administración de plataforma'),
      actions: [
        if (widget.mfaReady)
          IconButton(
            tooltip: 'Actualizar estadísticas',
            icon: const Icon(Icons.refresh),
            onPressed: busy ? null : () => run(load),
          ),
        TextButton(
          onPressed: busy ? null : widget.onSignOut,
          child: const Text('Salir'),
        ),
      ],
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: widget.mfaReady ? 920 : 640),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                'Cuenta separada de las clínicas. Aprobar acceso beta no verifica una cédula ni concede permisos clínicos.',
              ),
              if (error != null) Text(error!),
              if (!widget.mfaReady) ...[
                const SizedBox(height: 16),
                const Text(
                  'Completa el segundo factor para administrar la plataforma.',
                ),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => run(() async {
                          final value = await widget.repository.prepareMfa();
                          if (mounted) setState(() => setup = value);
                        }),
                  child: const Text('Preparar 2FA'),
                ),
                if (setup?.uri != null)
                  Center(
                    child: QrImageView(
                      data: setup!.uri!,
                      size: 180,
                      backgroundColor: Colors.white,
                    ),
                  ),
                if (setup?.secret != null) ...[
                  const Text(
                    'Clave para tu autenticador. No la compartas por chat.',
                  ),
                  SelectableText(setup!.secret!),
                ],
                if (setup != null) ...[
                  TextField(
                    controller: code,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: 'Código del autenticador',
                    ),
                  ),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () => run(() async {
                            await widget.repository.verifyMfa(
                              setup!.factorId,
                              code.text.trim(),
                            );
                            code.clear();
                            await widget.onVerified();
                          }),
                    child: const Text('Verificar 2FA'),
                  ),
                ],
              ] else ...[
                const SizedBox(height: 16),
                PlatformGrowthPanel(growth: growth, usage: usage),
                const SizedBox(height: 24),
                Text(
                  'Gestión de acceso',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Correo de la persona',
                  ),
                ),
                TextField(
                  controller: reason,
                  maxLength: 1000,
                  decoration: const InputDecoration(
                    labelText:
                        'Motivo de aprobación o revocación (mínimo 5 caracteres)',
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () => run(() async {
                              await widget.repository.setEmail(
                                email.text,
                                true,
                                reason.text,
                              );
                              await load();
                            }),
                      child: const Text('Aprobar correo'),
                    ),
                    OutlinedButton(
                      onPressed: busy
                          ? null
                          : () => run(() async {
                              await widget.repository.setEmail(
                                email.text,
                                false,
                                reason.text,
                              );
                              await load();
                            }),
                      child: const Text('Revocar correo'),
                    ),
                    OutlinedButton(
                      onPressed: busy ? null : () => run(createInvite),
                      child: const Text('Invitación de un uso · 24 h'),
                    ),
                    TextButton(
                      onPressed: busy ? null : () => run(load),
                      child: const Text('Actualizar'),
                    ),
                  ],
                ),
                if (widget.repository is PlatformProfessionalRepository)
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => PlatformProfessionalScreen(
                                repository:
                                    widget.repository
                                        as PlatformProfessionalRepository,
                              ),
                            ),
                          ),
                    icon: const Icon(VetIcons.shieldCheck),
                    label: const Text('Habilitaciones profesionales globales'),
                  ),
                if (widget.repository is PlatformCatalogSupervisorRepository)
                  OutlinedButton.icon(
                    onPressed: busy
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  PlatformCatalogSupervisorScreen(
                                    repository:
                                        widget.repository
                                            as PlatformCatalogSupervisorRepository,
                                  ),
                            ),
                          ),
                    icon: const Icon(VetIcons.verified),
                    label: const Text('Supervisores del catálogo'),
                  ),
                for (final section in [
                  'approvals',
                  'invites',
                  'enrollments',
                ]) ...[
                  const Divider(),
                  Text(
                    {
                      'approvals': 'Correos aprobados / revocados',
                      'invites': 'Invitaciones',
                      'enrollments': 'Inscripciones',
                    }[section]!,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final row in (data?[section] as List? ?? []).cast<Map>())
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${row['email']}'),
                      subtitle: Text(
                        section == 'approvals'
                            ? (row['enabled'] == true ? 'Aprobado' : 'Revocado')
                            : section == 'invites'
                            ? 'Vence: ${row['expires_at']} · ${row['revoked_at'] != null
                                  ? 'revocada'
                                  : row['consumed_at'] != null
                                  ? 'usada'
                                  : 'pendiente'}'
                            : 'Vence: ${row['expires_at']} · ${row['revoked_at'] != null ? 'revocada' : 'inscrita'}',
                      ),
                      trailing:
                          section == 'invites' && row['revoked_at'] == null
                          ? IconButton(
                              tooltip: 'Revocar invitación',
                              onPressed: busy
                                  ? null
                                  : () => run(() async {
                                      await widget.repository.revokeInvite(
                                        row['id'] as String,
                                        reason.text,
                                      );
                                      await load();
                                    }),
                              icon: const Icon(VetIcons.block),
                            )
                          : null,
                    ),
                ],
              ],
              if (busy) const Center(child: CircularProgressIndicator()),
            ],
          ),
        ),
      ),
    ),
  );
}
