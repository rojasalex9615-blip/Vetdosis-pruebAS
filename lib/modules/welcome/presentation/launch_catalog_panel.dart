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
        const Card(
          child: ListTile(
            leading: Icon(VetIcons.hospital),
            title: Text('Plan Hospital · Próximamente'),
            subtitle: Text(
              'Para hospitales y grupos con varias sucursales; administración, usuarios y límites ampliados. Sin precio anunciado.',
            ),
          ),
        ),
        const SizedBox(height: 8),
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
      return Card(child: Padding(
        padding: const EdgeInsets.all(14), child: child,
      ));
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
