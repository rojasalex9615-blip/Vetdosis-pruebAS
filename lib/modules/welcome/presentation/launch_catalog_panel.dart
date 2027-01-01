import '../../../vet_ui/vet_format.dart';
import 'package:flutter/material.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_theme.dart';
import '../../../core/widgets/workspace_panel.dart';
import '../domain/product_catalog.dart';

class LaunchCatalogPanel extends StatelessWidget {
  const LaunchCatalogPanel({super.key, this.showRoadmap = true});
  final bool showRoadmap;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Planes de lanzamiento', style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        const Text(
          'Precios de referencia en MXN, IVA incluido, para las primeras 100 suscripciones de pago. La tarifa de lanzamiento se mantiene mientras la suscripción siga activa.',
        ),
        const SizedBox(height: 8),
        _LaunchOfferSurface(
          accent: VetColors.brandAqua,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Gratis', style: theme.textTheme.titleSmall),
              Text(r'$0 MXN/mes', style: theme.textTheme.titleMedium),
              const Text('Acceso permanente, sin tarjeta ni cargos.'),
              const SizedBox(height: 6),
              const Text(freePlanSummary),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Text(launchTrialNotice),
        const SizedBox(height: 8),
        for (final offer in launchOffers)
          _LaunchOfferSurface(
            accent: _offerAccent(offer.code),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      offer.code == 'clinic'
                          ? VetIcons.usersGroup
                          : offer.code == 'individual_complete'
                          ? VetIcons.certificate
                          : VetIcons.user,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        offer.name,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '\$${offer.launchPesos} MXN/mes',
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(
                      'Regular: \$${offer.regularPesos} MXN/mes',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Anual: \$${VetFormat.thousands(offer.launchAnnualPesos)} MXN de lanzamiento · regular \$${VetFormat.thousands(offer.regularAnnualPesos)} MXN',
                  style: theme.textTheme.bodySmall,
                ),
                ExpansionTile(
                  shape: const Border(),
                  collapsedShape: const Border(),
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Qué incluye'),
                  children: [
                    for (final feature in offer.features)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(VetIcons.check, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                feature,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        if (theme.extension<WorkspaceStyle>()?.neumorphic == true)
          const _UpcomingCard(
            title: 'Plan Hospital',
            detail: _hospitalDetail,
            hospital: true,
          )
        else
          const Card(
            child: ListTile(
              leading: Icon(VetIcons.hospital),
              title: Text('Plan Hospital · Próximamente'),
              subtitle: Text(_hospitalDetail),
            ),
          ),
        const SizedBox(height: 16),
        Text(
          'La prueba y los cobros aún no están activos. Las extensiones no están habilitadas. El anual equivale a diez mensualidades: dos meses de ahorro (16.7% frente a doce pagos mensuales). Los beneficios vigentes se consultan en tu acceso actual.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (showRoadmap) const LaunchRoadmap(),
      ],
    );
  }
}

Color _offerAccent(String code) => switch (code) {
  'individual_complete' => VetColors.violet,
  'clinic' => VetColors.brandSky,
  _ => VetColors.brandAqua,
};

/// Keep the original classic card and use the same two-tone Neu finish
/// as the home summary, only for the paid launch offers.
class _LaunchOfferSurface extends StatelessWidget {
  const _LaunchOfferSurface({required this.child, required this.accent});
  final Widget child;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    if (Theme.of(context).extension<WorkspaceStyle>()?.neumorphic != true) {
      return Card(
        child: Padding(padding: const EdgeInsets.all(14), child: child),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: VetCard(
        accent: accent,
        glassPanel: true,
        padding: const EdgeInsets.all(14),
        child: child,
      ),
    );
  }
}

class LaunchRoadmap extends StatelessWidget {
  const LaunchRoadmap({super.key});
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 16),
      Text('Próximamente', style: Theme.of(context).textTheme.titleMedium),
      for (final item in comingSoonFeatures)
        if (Theme.of(context).extension<WorkspaceStyle>()?.neumorphic == true)
          _UpcomingCard(title: item.$1, detail: item.$2)
        else
          Card(
            child: ListTile(
              dense: true,
              leading: const Icon(VetIcons.clock),
              title: Text(item.$1),
              subtitle: Text(
                item.$2,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ),
    ],
  );
}

const _hospitalDetail =
    'Para hospitales y grupos con varias sucursales; administración, usuarios y límites ampliados. Sin precio anunciado.';

class _UpcomingCard extends StatelessWidget {
  const _UpcomingCard({
    required this.title,
    required this.detail,
    this.hospital = false,
  });
  final String title;
  final String detail;
  final bool hospital;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, accent) = hospital
        ? (VetIcons.hospital, VetColors.lilac)
        : switch (title) {
            'Automatizaciones del asistente IA' => (
              Icons.auto_awesome,
              VetColors.violet,
            ),
            'Pasarela de pagos' => (Icons.credit_card, VetColors.brandAqua),
            'Pagos por transferencia' => (
              Icons.account_balance_outlined,
              VetColors.brandSky,
            ),
            'Mensajes programados por WhatsApp' => (
              Icons.chat_outlined,
              VetColors.mint,
            ),
            'Página online gratis' => (Icons.language, VetColors.brandSky),
            'Planes por especialidad' => (
              Icons.medical_services_outlined,
              VetColors.lilac,
            ),
            _ => (VetIcons.clock, VetColors.violet),
          };
    final card = VetCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VetIconBox(icon: icon, accent: accent, size: 40, softGlyphGlow: true),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: hospital
                      ? theme.textTheme.titleMedium
                      : theme.textTheme.titleSmall,
                ),
                if (hospital) ...[
                  const SizedBox(height: 6),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: accent.withValues(alpha: .5)),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      child: Text(
                        'Próximamente',
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 6),
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 2),
      child: hospital
          ? CustomPaint(
              foregroundPainter: const _HospitalOutline(),
              child: card,
            )
          : card,
    );
  }
}

class _HospitalOutline extends CustomPainter {
  const _HospitalOutline();
  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    const gradient = LinearGradient(
      colors: [Color(0xAB9473ED), Color(0x70FFFFFF), Color(0x9900BDB4)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bounds.deflate(.5), const Radius.circular(23.5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = gradient.createShader(bounds),
    );
  }

  @override
  bool shouldRepaint(_HospitalOutline oldDelegate) => false;
}
