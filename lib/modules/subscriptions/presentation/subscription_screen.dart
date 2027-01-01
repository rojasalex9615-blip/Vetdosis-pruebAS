import '../../welcome/domain/product_catalog.dart' show launchTrialNotice, freePlanSummary;
import '../../welcome/presentation/launch_catalog_panel.dart';
import 'storage_budget_panel.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/widgets/accent_glow.dart';
import '../../../core/domain/portal_continuation.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_format.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_theme.dart';
import '../../auth/domain/clinic_membership.dart';
import '../../patients/presentation/patient_view_model.dart'
    show newOperationId;
import '../domain/subscription_repository.dart';
import 'subscription_view_model.dart';

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({
    super.key,
    required this.repository,
    required this.member,
    this.canManageWorkspace = false,
    this.onOpenCatalog,
  });
  final SubscriptionRepository repository;
  final ClinicMembership member;
  final bool canManageWorkspace;
  final VoidCallback? onOpenCatalog;
  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  late final model = SubscriptionViewModel(
    widget.repository,
    widget.member.clinicId,
  );
  String period = 'monthly';
  bool saving = false;
  bool get canManageWorkspace =>
      widget.canManageWorkspace || model.data['can_manage'] == true;
  String? selectedInterest;
  bool planMatchesWorkspace(String code) {
    final workspace = model.data['workspace'];
    final kind = workspace is Map ? workspace['kind'] : null;
    return (kind == 'personal' &&
            const ['individual', 'individual_complete'].contains(code)) ||
        (kind == 'clinic' && code == 'clinic');
  }

  List<String> get interestCodes {
    if (model.data['billing_enabled'] != false ||
        model.error != null ||
        !canManageWorkspace) {
      return const [];
    }
    final plans = model.data['plans'];
    if (plans is! List) return const [];
    // Do not reinterpret a legacy Individual plan as Individual Completo.
    // Only present codes actually returned by the authoritative backend.
    return [
      for (final code in ['individual', 'individual_complete', 'clinic'])
        if (planMatchesWorkspace(code) &&
            plans.any((p) => p is Map && p['code'] == code))
          code,
    ];
  }

  String? get interestCode {
    final choices = interestCodes;
    return choices.contains(selectedInterest)
        ? selectedInterest
        : choices.isEmpty
        ? null
        : choices.first;
  }

  String interestLabel(String code) => switch (code) {
    'individual_complete' => 'Individual Completo',
    'clinic' => 'Espacio de clínica',
    _ => 'Espacio individual',
  };

  @override
  void initState() {
    super.initState();
    model.load();
  }

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  String price(dynamic cents) => VetFormat.moneyFromCents(cents);

  Future<void> request(String code) async {
    if (saving || model.busy || model.error != null || !canManageWorkspace) {
      return;
    }
    if (model.data['billing_enabled'] != true && !interestCodes.contains(code)) {
      return;
    }
    setState(() => saving = true);
    try {
      await widget.repository.request(
        widget.member.clinicId,
        code,
        period,
        newOperationId(),
      );
      await model.load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Interés registrado. No hubo cobro ni activación de pago.',
            ),
          ),
        );
        if (model.data['billing_enabled'] == false) {
          await openPortalContinuation(PortalContinuation.interest);
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo registrar la solicitud.')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> startTrial(String code) async {
    final repository = widget.repository;
    if (repository is! LaunchTrialRepository || saving || model.busy ||
        (model.data['launch_trial'] as Map?)?['eligible'] != true) {
      return;
    }
    setState(() => saving = true);
    try {
      final claim = await (repository as LaunchTrialRepository).startTrial(
        widget.member.clinicId,
        code,
      );
      await model.load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Prueba gratuita de ${claim['days']} días activada. No se realizó ningún cobro.'),
        ));
      }
    } catch (_) {
      await model.load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('No se pudo activar la prueba. Consulta el estado y los permisos.'),
        ));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> checkout(Map request) async {
    final repo = widget.repository;
    final eligibility = model.data['launch_checkout'] as Map?;
    if (repo is! PaidCheckoutRepository || model.data['billing_enabled'] != true ||
        eligibility?['eligible'] != true || model.busy || saving || !canManageWorkspace) { return; }
    final plan = request['plan_code'];
    final billingPeriod = request['period'];
    final offerType = eligibility?['offer_type'];
    final requestId = request['id'];
    if (plan is! String || billingPeriod is! String || requestId is! String ||
        (billingPeriod != 'monthly' && billingPeriod != 'annual') ||
        (offerType != 'launch' && offerType != 'regular') ||
        request['requested_by'] != widget.member.userId) { return; }
    dynamic rawAmount;
    if (offerType == 'regular') {
      rawAmount = request['price_cents'];
    } else {
      for (final o in model.data['launch_offers'] as List? ?? []) {
        if (o is Map && o['plan_code'] == plan) {
          rawAmount = o[billingPeriod == 'annual' ? 'launch_annual_cents' : 'launch_monthly_cents'];
          break;
        }
      }
    }
    final amount = int.tryParse('$rawAmount');
    if (amount == null || amount <= 0) return;
    final frequency = billingPeriod == 'annual' ? 'cada año' : 'cada mes';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirma el precio recurrente'),
        content: Text(
          '${interestLabel(plan)}\n${price(amount)}, IVA incluido, $frequency.\n'
          '${offerType == 'launch' ? 'Precio de lanzamiento mientras la suscripción permanezca activa, sujeto a cupo confirmado por el servidor.' : 'Precio regular, sin promoción de lanzamiento.'}\n'
          'No se cobrará al confirmar esta pantalla; se abrirá Stripe para decidir si deseas pagar. No hay suscripción automática desde una prueba gratis.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Continuar a Stripe')),
        ],
      ),
    );
    if (!mounted || confirmed != true || saving || model.busy) return;
    setState(() => saving = true);
    try {
      final url = await (repo as PaidCheckoutRepository).checkoutConfirmed(
        request: requestId, plan: plan, period: billingPeriod,
        amountCents: amount, offerType: offerType as String,
      );
      final uri = Uri.parse(url);
      if (uri.scheme != 'https' || uri.host != 'checkout.stripe.com') {
        throw const FormatException('Enlace de pago no válido.');
      }
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        throw const FormatException('No se pudo abrir el navegador de pago.');
      }
    } catch (_) {
      if (mounted) {
        await model.load();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No se pudo abrir el pago seguro. Revisa la disponibilidad y confirma el precio nuevamente.')),
          );
        }
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> redeem() async {
    try {
      await widget.repository.redeem(widget.member.clinicId, newOperationId());
      await model.load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo canjear. Revisa puntos, permisos y reglas vigentes.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) {
      final theme = Theme.of(context);
      final grants = model.data['grants'] as List? ?? [];
      final effective = model.data['effective'] as Map?;
      final workspace = model.data['workspace'] as Map?;
      final trial = model.data['launch_trial'] as Map?;
      final trialClaim = trial?['claim'] as Map?;
      final trialCode = trial?['plan_code'];
      final trialActive = trialClaim?['active'] == true;
      final checkoutState = model.data['launch_checkout'] as Map?;
      final checkoutEligible = checkoutState?['eligible'] == true && !trialActive && widget.repository is PaidCheckoutRepository;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AccentIcon(VetIcons.certificate, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Planes, pagos y beneficios',
                      style: theme.textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      model.data['billing_enabled'] == true
                          ? 'Consulta tu plan, precios y pagos confirmados. El consumo de tu API key depende de tu proveedor.'
                          : 'Planes de lanzamiento en MXN. Los cobros siguen desactivados. El consumo de tu API key depende de tu proveedor.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Actualizar planes y estado',
                onPressed: model.busy || saving ? null : model.load,
                icon: const Icon(VetIcons.refresh),
              ),
            ],
          ),
          if (model.busy || saving) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(),
          ],
          if (model.error != null) ...[
            const SizedBox(height: 10),
            VetCallout(
              text: model.error!,
              kind: VetBadgeKind.danger,
              icon: VetIcons.alertTriangle,
            ),
          ],
          if (trial != null && (trialClaim != null || trial['eligible'] == true)) ...[
            const SizedBox(height: 12),
            VetCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Prueba gratuita · ${interestLabel('$trialCode')}',
                    style: theme.textTheme.titleMedium),
                  const SizedBox(height: 8),
                  if (trialClaim != null)
                    Text(trialActive
                      ? 'Tu prueba termina el ${VetFormat.dateFromIso(trialClaim['ends_at'])}. No hay renovación automática.'
                      : 'Tu prueba terminó. El acceso vuelve a Gratis si no tienes otro plan vigente.'),
                  if (trial['eligible'] == true &&
                      widget.repository is LaunchTrialRepository &&
                      trialCode is String) ...[
                    const Text('15 días gratis; 30 días para los primeros registros elegibles de lanzamiento. Sin tarjeta ni cobro automático. Una prueba por cuenta y espacio. Al terminar, vuelve a Gratis salvo otro plan vigente.'),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: saving || model.busy ? null : () => startTrial(trialCode),
                      child: const Text('Activar prueba gratis'),
                    ),
                  ],
                  const Text('Los datos existentes no se eliminan al terminar la prueba. Las nuevas altas quedan sujetas a los límites del plan vigente.'),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (effective != null) ...[
            AccentGlow(
              color: theme.colorScheme.primary,
              radius: 28,
              emphasis: 0.6,
              child: VetCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(VetIcons.shieldCheck, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Acceso vigente: ${effective['name']}',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        const VetStatusBadge(
                          label: 'Plan activo',
                          kind: VetBadgeKind.success,
                        ),
                        if (workspace != null &&
                            VetFormat.enumLabel(
                                  workspace['kind'],
                                ).toLowerCase() !=
                                '${effective['name']}'.toLowerCase()) ...[
                          VetStatusBadge(
                            label: VetFormat.enumLabel(workspace['kind']),
                            kind: VetBadgeKind.information,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    VetDataRow(
                      label: 'Pacientes',
                      value:
                          '${model.data['patients']} de ${effective['patient_limit']}',
                      icon: VetIcons.paw,
                    ),
                    VetDataRow(
                      label: 'Almacenamiento',
                      value:
                          '${storagePercent(model.data['usage_bytes'], effective['storage_bytes'])} de ${storageSize(effective['storage_bytes'])}',
                      icon: VetIcons.folder,
                    ),
                    VetDataRow(
                      label: 'Consultas con clave propia por día',
                      value: '${effective['ai_daily']}',
                      icon: VetIcons.robot,
                    ),
                    VetDataRow(
                      label: 'Créditos de lealtad',
                      value: '${model.data['reward_points']}',
                      icon: VetIcons.gift,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            StorageBudgetPanel(
              used: model.data['usage_bytes'],
              limit: effective['storage_bytes'],
              personal: workspace?['kind'] == 'personal',
            ),
            const SizedBox(height: 14),
          ],
          if (canManageWorkspace &&
              widget.repository is PaymentHistoryRepository) ...[
            PaymentHistoryPanel(
              repository: widget.repository as PaymentHistoryRepository,
              clinic: widget.member.clinicId,
            ),
            const SizedBox(height: 14),
          ],
          if (model.data['billing_enabled'] == true) ...[
            const VetCallout(
              text:
                  'El pago se realiza en una página segura del proveedor. VetDosis no solicita ni guarda número de tarjeta o CVV. El regreso a la app no confirma un pago: actualiza para consultar el estado verificado.',
              icon: VetIcons.lock,
              kind: VetBadgeKind.information,
            ),
            const SizedBox(height: 14),
            Center(
              child: Column(
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(
                        value: 'monthly',
                        icon: Icon(VetIcons.calendar),
                        label: Text('Mensual'),
                      ),
                      ButtonSegment(
                        value: 'annual',
                        icon: Icon(VetIcons.certificate),
                        label: Text('Anual'),
                      ),
                    ],
                    selected: {period},
                    onSelectionChanged: (s) => setState(() => period = s.first),
                  ),
                  if (period == 'annual')
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'El plan anual equivale a 10 mensualidades (ahorras 2 meses).',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (final p in model.data['plans'] as List? ?? []) ...[
              AccentGlow(
                color: theme.colorScheme.primary,
                enabled: effective?['code'] == p['code'],
                radius: 26,
                emphasis: 0.5,
                child: VetPlanCard(
                  name: '${p['name']}',
                  price: p['code'] == 'free'
                      ? r'$0 MXN/mes'
                      : price(
                          p[period == 'annual'
                              ? 'annual_cents'
                              : 'monthly_cents'],
                        ),
                  current: effective?['code'] == p['code'],
                  rows: [
                    VetDataRow(
                      label: 'Pacientes',
                      value: '${p['patient_limit']}',
                      icon: VetIcons.paw,
                    ),
                    VetDataRow(
                      label: 'Almacenamiento',
                      value: storageSize(p['storage_bytes']),
                      icon: VetIcons.folder,
                    ),
                    VetDataRow(
                      label: 'Consultas con clave propia por día',
                      value: '${p['ai_daily']}',
                      icon: VetIcons.robot,
                    ),
                  ],
                  note: p['team'] == true
                      ? 'Todos los integrantes de la clínica; sin cobro por asiento.'
                      : 'Inventario, ventas y corte manual propios; sin equipo compartido.',
                  footer:
                      p['code'] != 'free' &&
                          canManageWorkspace &&
                          planMatchesWorkspace('${p['code']}')
                      ? FilledButton.tonal(
                          onPressed: saving
                              ? null
                              : () => request(p['code'] as String),
                          child: const Text('Registrar interés (sin cobro)'),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 12),
            ],
          ] else ...[
            if (interestCode != null) ...[
              VetCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Interés de suscripción',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 8),
                    if (interestCodes.length > 1)
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          for (final code in interestCodes)
                            ChoiceChip(
                              label: Text(interestLabel(code)),
                              selected: interestCode == code,
                              onSelected: saving || model.busy
                                  ? null
                                  : (_) => setState(() => selectedInterest = code),
                            ),
                        ],
                      )
                    else
                      Text(interestLabel(interestCode!)),
                    const SizedBox(height: 8),
                    const Text(
                      'Registra tu interés sin cobro ni activación automática. '
                      'No reserva una tarifa ni garantiza una oferta de lanzamiento. '
                      'Los precios de cobro se confirmarán cuando estén disponibles.',
                    ),
                    const SizedBox(height: 8),
                    SegmentedButton<String>(
                      segments: const [
                        ButtonSegment(value: 'monthly', label: Text('Mensual')),
                        ButtonSegment(value: 'annual', label: Text('Anual')),
                      ],
                      selected: {period},
                      onSelectionChanged: saving || model.busy
                          ? null
                          : (s) => setState(() => period = s.first),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      onPressed: saving || model.busy
                          ? null
                          : () {
                              final code = interestCode;
                              if (code != null) request(code);
                            },
                      child: const Text('Registrar interés (sin cobro)'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (widget.onOpenCatalog == null)
              const LaunchCatalogPanel()
            else
              VetCard(
                accent: VetColors.brandSky,
                glassPanel: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Catálogo de planes y servicios', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 6),
                    const Text(r'Gratis · $0 MXN/mes. Acceso permanente sin tarjeta ni cargos.'),
                     const SizedBox(height: 4),
                     const Text(freePlanSummary),
                     const SizedBox(height: 4),
                     const Text(launchTrialNotice),
                     const Text('Prueba y cobros aún desactivados. Consulta precios de referencia y beneficios en Producto y costos.'),
                    const SizedBox(height: 8),
                    VetSurfaceAction(label: 'Ver producto y costos', icon: VetIcons.arrowForward, accent: VetColors.brandSky, onPressed: widget.onOpenCatalog),
                  ],
                ),
              ),
            if (model.data['billing_enabled'] == false &&
                model.error == null &&
                (model.data['requests'] as List? ?? []).isNotEmpty) ...[
              const SizedBox(height: 14),
              VetCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Solicitudes registradas',
                      style: theme.textTheme.titleMedium,
                    ),
                    const Text(
                      'Aquí puedes consultar las solicitudes guardadas. '
                      'No son comprobantes de pago ni de acceso activo.',
                    ),
                    for (final r in model.data['requests'] as List)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(VetIcons.receipt),
                        title: Text(
                          r['plan_code'] == 'individual'
                              ? 'Espacio individual'
                              : r['plan_code'] == 'individual_complete'
                              ? 'Individual Completo'
                              : r['plan_code'] == 'clinic'
                                  ? 'Espacio de clínica'
                                  : 'Solicitud de plan',
                        ),
                        subtitle: Text(
                          r['period'] == 'annual'
                              ? 'Anual'
                              : r['period'] == 'monthly'
                                  ? 'Mensual'
                                  : 'Periodo no disponible',
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
          if (model.data['reward_enabled'] == true && canManageWorkspace) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: FilledButton.tonalIcon(
                onPressed: () => redeem(),
                icon: const Icon(VetIcons.gift),
                label: const Text('Canjear puntos por beneficio temporal'),
              ),
            ),
          ],
          if (model.data['billing_enabled'] == true && checkoutState?['status'] == 'capacity_pending')
            const VetNote(text: 'Hay lugares de lanzamiento reservados, pero aún no pagados. Espera la confirmación: no se aplicará un precio regular sin tu consentimiento.', icon: VetIcons.lock),
          if (model.data['billing_enabled'] == true && (trialActive || checkoutState?['status'] == 'trial_active'))
            const VetNote(text: 'Tu prueba gratis está activa. No pediremos tarjeta ni iniciaremos cobros; podrás elegir un plan al finalizar.', icon: VetIcons.gift),
          if (model.data['billing_enabled'] == true && checkoutEligible)
            for (final r in model.data['requests'] as List? ?? [])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: FilledButton.icon(
                  onPressed: !model.busy && !saving && r['requested_by'] == widget.member.userId
                      ? () => checkout(r as Map)
                      : null,
                  icon: const Icon(VetIcons.lock),
                  label: Text(
                    'Abrir pago seguro · ${r['plan_code']} ${r['period']}',
                  ),
                ),
              ),
          const SizedBox(height: 12),
          const VetNote(
            text:
                'Los beneficios beta/regalo vencen en la fecha indicada. Un plan vencido conserva tus registros y permite exportar; no borra datos ni modifica tu rol.',
            icon: VetIcons.gift,
          ),
          if (grants.isNotEmpty) ...[
            const SizedBox(height: 14),
            VetCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(VetIcons.gift, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Beneficios y accesos de cortesía',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final g in grants)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(VetIcons.certificate),
                      title: Text(
                        grantTitle(g['source'], g['plan_code']),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${VetFormat.dateFromIso(g['starts_at'])} → ${VetFormat.dateFromIso(g['ends_at'])}',
                      ),
                      trailing: VetStatusBadge(
                        label: g['revoked'] == true ? 'Revocado' :
                            (DateTime.tryParse('${g['ends_at']}')?.isAfter(DateTime.now()) == true ? 'Vigente' : 'Finalizado'),
                        kind: g['revoked'] == true || DateTime.tryParse('${g['ends_at']}')?.isAfter(DateTime.now()) != true
                            ? VetBadgeKind.warning
                            : VetBadgeKind.success,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class PaymentHistoryPanel extends StatefulWidget {
  const PaymentHistoryPanel({
    super.key,
    required this.repository,
    required this.clinic,
  });
  final PaymentHistoryRepository repository;
  final String clinic;
  @override
  State<PaymentHistoryPanel> createState() => _PaymentHistoryPanelState();
}

class _PaymentHistoryPanelState extends State<PaymentHistoryPanel> {
  late Future<List<Map<String, dynamic>>> result = widget.repository
      .paymentHistory(widget.clinic);
  @override
  Widget build(BuildContext context) => VetCard(
    child: ExpansionTile(
      leading: const Icon(VetIcons.receipt),
      title: const Text(
        'Historial de pagos de la suscripción',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      childrenPadding: const EdgeInsets.only(top: 8, bottom: 8),
      children: [
        const Text(
          'Estos pagos corresponden a VetDosis Pro. Los cobros a tus clientes se registran en Inventario y caja.',
        ),
        const SizedBox(height: 8),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: result,
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              );
            }
            if (s.hasError) {
              return const Text('No se pudo consultar el historial de pagos.');
            }
            if (s.data == null || s.data!.isEmpty) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('Sin pagos confirmados.'),
              );
            }
            return Column(
              children: [
                for (final p in s.data!)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      VetIcons.checkCircle,
                      color: VetColors.success,
                    ),
                    title: Text(
                      'Pago confirmado · \$${((p['amount_cents'] as num) / 100).toStringAsFixed(2)} ${p['currency']}',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      '${p['provider']} · ${VetFormat.dateFromIso(p['period_start'])} → ${VetFormat.dateFromIso(p['period_end'])}',
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(VetIcons.refresh, size: 16),
            onPressed: () => setState(
              () => result = widget.repository.paymentHistory(widget.clinic),
            ),
            label: const Text('Actualizar pagos'),
          ),
        ),
      ],
    ),
  );
}

String storageSize(dynamic value) => VetFormat.size(value);

String storagePercent(dynamic used, dynamic limit) {
  final u = (num.tryParse('$used') ?? 0).toDouble();
  final l = (num.tryParse('$limit') ?? 0).toDouble();
  if (l <= 0) return '0.0%';
  return '${(u / l * 100).toStringAsFixed(1)}%';
}

String grantTitle(dynamic source, dynamic planCode) {
  final s = '$source'.toLowerCase() == 'beta' || '$source' == 'beta_grant'
      ? 'Acceso anticipado beta'
      : '$source' == 'trial'
      ? 'Prueba gratuita'
      : '$source' == 'founder_gift'
      ? 'Cortesía de lanzamiento'
      : '$source';
  final p = switch ('$planCode'.toLowerCase()) {
    'clinic' => 'Clínica',
    'individual' => 'Individual',
    'individual_complete' => 'Individual Completo',
    'free' => 'Gratis',
    _ => '$planCode',
  };
  return '$s · $p';
}
