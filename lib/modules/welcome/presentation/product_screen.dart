import 'launch_catalog_panel.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/accent_glow.dart';
import '../../../core/widgets/workspace_panel.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';

const productTools = <(String, String, String)>[
  (
    'Cálculos y dosis',
    'Peso, especie y presentación; cálculos separados de la interfaz.',
    'Cálculo rápido',
  ),
  (
    'Pacientes y expedientes',
    'Historia clínica, peso y seguimiento del paciente.',
    'Pacientes',
  ),
  (
    'Hospitalización',
    'Tratamientos, responsables y avisos programados.',
    'Hospitalización',
  ),
  (
    'Urgencias y cuidados críticos',
    'Abre o retoma un episodio desde el caso del paciente.',
    'Urgencias y cuidados críticos',
  ),
  (
    'Control de RPBI',
    'Registro de residuos peligrosos biológico-infecciosos de la clínica.',
    'Control de RPBI',
  ),
  (
    'Formatos y recetas',
    'Plantillas por clínica, firma y PDF para revisión.',
    'Formatos',
  ),
  (
    'Inventario y caja',
    'Lotes, caducidades, ventas y pagos manuales.',
    'Inventario',
  ),
  (
    'Agenda y equipo',
    'Citas, estética, servicios y organización por permisos.',
    'Agenda',
  ),
  (
    'Asistente IA',
    'Ayuda de uso incluida por temas; chat con proveedor propio, historial y contexto optativos.',
    'Asistente IA',
  ),
  (
    'Respaldo y reportes',
    'Exportación operacional y estadísticas por permisos.',
    'Estadísticas y respaldo',
  ),
];

class ProductScreen extends StatelessWidget {
  const ProductScreen({super.key, this.onNavigate});
  final void Function(String)? onNavigate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AccentIcon(VetIcons.paw, size: 32),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('VetDosis Pro', style: theme.textTheme.headlineLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Tu trabajo veterinario, organizado en un mismo espacio.',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Para México, en Android, iPhone y navegador. Trabaja de forma individual o con tu clínica, con acceso según el rol de cada integrante.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Herramientas integradas',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Diseñadas específicamente para la práctica médica diaria.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        for (final tool in productTools) ...[
          VetCard(
            accent: sectionAccent(tool.$3),
            glassPanel: true,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: InkWell(
              onTap: onNavigate == null ? null : () => onNavigate!(tool.$3),
              borderRadius: BorderRadius.circular(16),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: sectionAccent(tool.$3).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: sectionAccent(tool.$3).withValues(alpha: 0.28),
                      ),
                    ),
                    child: Icon(
                      sectionIcon(tool.$3),
                      color: sectionAccent(tool.$3),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tool.$1,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          tool.$2,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onNavigate != null) ...[
                    const SizedBox(width: 8),
                    Icon(
                      VetIcons.chevronRight,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 20),
        const LaunchCatalogPanel(),
        if (onNavigate != null) ...[
          const SizedBox(height: 16),
          AccentGlow(
            color: theme.colorScheme.primary,
            child: VetActionButton(
              label: 'Ver mi plan y pagos',
              icon: VetIcons.certificate,
              onPressed: () => onNavigate!('Planes'),
            ),
          ),
        ],
      ],
    );
  }
}
