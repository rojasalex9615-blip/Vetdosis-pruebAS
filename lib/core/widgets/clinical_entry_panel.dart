import 'package:flutter/material.dart';
import '../../modules/anesthesia/presentation/geriatric_anesthesia_review.dart';
import '../../vet_ui/vet_components.dart';
import '../../vet_ui/vet_icons.dart';
import '../../vet_ui/vet_theme.dart';

class ClinicalEntryPanel extends StatelessWidget {
  const ClinicalEntryPanel({
    super.key,
    required this.emergency,
    required this.onSelect,
    required this.onProtocols,
  });
  final bool emergency;
  final VoidCallback onSelect;
  final VoidCallback? onProtocols;
  @override
  Widget build(BuildContext context) {
    final categories = emergency
        ? const <(String, String, IconData, Color)>[
            (
              'Ingreso y triaje',
              'Recepción, valoración inicial y registro.',
              VetIcons.firstAidKit,
              VetColors.brandAqua,
            ),
            (
              'Evaluación e intervención',
              'Hallazgos y reevaluación del episodio.',
              VetIcons.clipboardList,
              VetColors.brandSky,
            ),
            (
              'RCP',
              'Registro de reanimación y eventos.',
              VetIcons.heartPulse,
              VetColors.lilac,
            ),
            (
              'Transfusión',
              'Registro y seguimiento vinculado al caso.',
              VetIcons.drop,
              VetColors.pink,
            ),
            (
              'Toxicología e intoxicaciones',
              'Exposición y hallazgos; registro descriptivo.',
              VetIcons.flask,
              VetColors.violet,
            ),
          ]
        : const <(String, String, IconData, Color)>[
            (
              'Evaluación preanestésica',
              'Antecedentes, exploración, ASA registrado por MVZ.',
              VetIcons.clipboardCheck,
              VetColors.brandAqua,
            ),
            (
              'Plan anestésico y analgesia',
              'Plan por etapas y contingencias.',
              VetIcons.document,
              VetColors.brandSky,
            ),
            (
              'Equipamiento y monitorización',
              'Registro de equipo y mediciones.',
              VetIcons.heartPulse,
              VetColors.lilac,
            ),
            (
              'Complicaciones y recuperación',
              'Incidencias, seguimiento y alta definidos por el MVZ.',
              VetIcons.checkCircle,
              VetColors.mint,
            ),
          ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VetCard(
          accent: emergency ? VetColors.brandSky : VetColors.lilac,
          glassPanel: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              VetSectionHeader(
                title: emergency ? 'Abrir episodio' : 'Abrir procedimiento',
                icon: emergency ? VetIcons.firstAidKit : VetIcons.heartPulse,
                accent: emergency ? VetColors.brandSky : VetColors.violet,
              ),
              Text(
                emergency
                    ? 'Selecciona el caso del paciente para abrir o continuar un episodio de urgencias.'
                    : 'Selecciona el caso del paciente para abrir o continuar un procedimiento anestésico.',
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                icon: const Icon(VetIcons.clipboardPaw, size: 18),
                onPressed: onSelect,
                label: Text(
                  emergency
                      ? 'Seleccionar caso de urgencias'
                      : 'Seleccionar caso anestésico',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const VetSectionHeader(title: 'Apartados del registro'),
        const Text(
          'Disponibles después de seleccionar el caso. No son indicaciones ni protocolos automáticos.',
        ),
        const SizedBox(height: 8),
        for (final category in categories)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: VetCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  VetIconBox(
                    icon: category.$3,
                    accent: category.$4,
                    size: 38,
                    softGlyphGlow: true,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          category.$1,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          category.$2,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        const VetSectionHeader(title: 'Consulta documental'),
        if (!emergency)
          VetCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const VetSectionHeader(
                  title: 'Anestesia en geriátricos',
                  icon: VetIcons.book,
                  bareIcon: true,
                  accent: VetColors.violet,
                ),
                const Text(
                  'Material de revisión y referencias. No equivale a un protocolo aprobado ni genera recomendaciones automáticas.',
                ),
                VetSurfaceAction(
                  label: 'Consultar revisión geriátrica',
                  icon: VetIcons.arrowForward,
                  accent: VetColors.violet,
                  onPressed: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(
                          title: const Text('Revisión geriátrica'),
                        ),
                        body: const SingleChildScrollView(
                          padding: EdgeInsets.all(16),
                          child: GeriatricAnesthesiaReview(),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (onProtocols != null) ...[
          const SizedBox(height: 12),
          VetCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                VetSectionHeader(
                  title: 'Protocolos de la clínica',
                  icon: VetIcons.documentCheck,
                  bareIcon: true,
                  accent: VetColors.turquoise,
                ),
                const Text(
                  'Consulta las versiones existentes según tu acceso. Los borradores no se consideran aprobados.',
                ),
                VetSurfaceAction(
                  label: 'Abrir biblioteca de protocolos',
                  icon: VetIcons.arrowForward,
                  accent: VetColors.mint,
                  onPressed: onProtocols!,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
