import '../../../core/widgets/accent_glow.dart';
import '../../../core/widgets/contrast.dart';
import '../../doses/presentation/commercial_package_dose_screen.dart';

import 'package:flutter/material.dart';

import '../../../core/widgets/workspace_panel.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_theme.dart';
import '../../auth/domain/clinic_membership.dart';
import '../data/settings_repository.dart';
import '../domain/module_access.dart';
import '../../clinic_experience/domain/clinic_experience.dart';
import '../domain/navigation_access.dart';
import '../domain/section_catalog.dart';
import '../../../vet_ui/vet_icons.dart';

/// Icono característico para cada grupo del menú, sin repetir los iconos
/// de las secciones hijas.
IconData sectionGroupIcon(String groupTitle) => switch (groupTitle) {
  'Atención y expedientes' => VetIcons.crossPaw,
  'Medicina clínica' => VetIcons.clinic,
  'Medicamentos y herramientas' => VetIcons.firstAidKit,
  'Producción animal' => VetIcons.cow,
  'Exóticos y silvestres' => VetIcons.turtle,
  'Administración y finanzas' => VetIcons.wallet,
  'Equipo y comunicación' => VetIcons.team,
  'Estadísticas y reportes' => VetIcons.pieChart,
  'Asistente IA' => VetIcons.aiSpark,
  'Revisión de catálogos' => VetIcons.verified,
  'Cuenta y ajustes' => VetIcons.settings,
  _ => VetIcons.grid,
};

class SectionMenu extends StatefulWidget {
  const SectionMenu({
    super.key,
    required this.onNavigate,
    this.member,
    this.access,
    this.experience,
    this.onAccount,
    this.initialGroup,
    this.currentPage,
    this.workAreas = defaultWorkAreas,
    this.includeAdmin = true,
    this.hideWorkAreaGroups = false,
  });
  final ValueChanged<String> onNavigate;
  final ClinicMembership? member;
  final ModuleAccess? access;
  final ClinicExperience? experience;
  final VoidCallback? onAccount;
  final String? initialGroup;
  final String? currentPage;
  final Set<String> workAreas;
  final bool includeAdmin;
  final bool hideWorkAreaGroups;
  @override
  State<SectionMenu> createState() => _SectionMenuState();
}

class _SectionMenuState extends State<SectionMenu> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final filtered = <SectionGroup>[];
    final colors = Theme.of(context).colorScheme;
    Color groupColor(SectionGroup group) {
      final index = sectionGroups.indexWhere(
        (item) => item.title == group.title,
      );
      return readableOn(
        _groupAccents[index % _groupAccents.length],
        colors.surface,
      );
    }

    for (final group in sectionGroups) {
      // Producción animal y Exóticos ya se eligen arriba, en el Área de
      // trabajo del cajón: repetirlos aquí como grupos de sección confunde.
      if (widget.hideWorkAreaGroups &&
          (group.title == 'Producción animal' ||
              group.title == 'Exóticos y silvestres')) {
        continue;
      }
      if (group.area == 'admin') {
        final adminIncluded =
            widget.includeAdmin ||
            widget.workAreas.contains('small') ||
            widget.workAreas.contains('exotic');
        if (!adminIncluded) continue;
      } else if (group.area != 'core' &&
          !widget.workAreas.contains(group.area)) {
        continue;
      }
      final authorized = group.pages
          .where(
            (page) =>
                (page != 'Mi cuenta y clínicas' || widget.onAccount != null) &&
                navigationAllowed(page, widget.member, widget.access) &&
                (widget.experience?.visible(page) ?? true),
          )
          .toList();
      if (authorized.isEmpty) continue;
      bool matches(String page) =>
          normalizeSection(page).contains(query) ||
          normalizeSection(group.title).contains(query);
      final pages = authorized.where(matches).toList();
      final planned = group.planned.where(matches).toList();
      if (pages.isNotEmpty || planned.isNotEmpty) {
        filtered.add(SectionGroup(group.title, pages, planned: planned));
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Herramientas y gestión de tu espacio.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        TextField(
          decoration: const InputDecoration(
            labelText: 'Buscar secciones',
            prefixIcon: Icon(VetIcons.search, color: VetColors.muted),
          ),
          onChanged: (value) => setState(() => query = normalizeSection(value)),
        ),
        const SizedBox(height: 16),
        if (filtered.isEmpty)
          const VetNotice(
            text: 'No hay secciones disponibles para esa búsqueda.',
            icon: VetIcons.searchOff,
          ),
        for (final group in filtered)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: VetCard(
              padding: EdgeInsets.zero,
              accent: groupColor(group),
              glassPanel: true,
              child: Theme(
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  key: ValueKey((group.title, query, widget.initialGroup)),
                  leading: AccentIcon(
                    sectionGroupIcon(group.title),
                    size: 26,
                    color: groupColor(group),
                    enabled: group.pages.contains(widget.currentPage),
                  ),
                  title: Text(
                    group.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  subtitle: Text(
                    group.pages.contains(widget.currentPage)
                        ? 'En uso · ${widget.currentPage}'
                        : '${group.pages.length + group.planned.length} secciones',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  initiallyExpanded:
                      query.isNotEmpty || widget.initialGroup == group.title,
                  childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                  children: [
                    for (final page in group.planned)
                      ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        leading: const Icon(VetIcons.clock),
                        title: Text(page),
                        trailing: const VetStatusBadge(
                          label: 'En preparación',
                          kind: VetBadgeKind.unverified,
                        ),
                        enabled: false,
                      ),
                    for (final page in group.pages)
                      ListTile(
                        selected: widget.currentPage == page,
                        selectedTileColor: Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: .12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        leading: Icon(
                          sectionIcon(page),
                          color: groupColor(group),
                          size: 24,
                        ),
                        title: Text(page),
                        trailing: widget.currentPage == page
                            ? const Icon(Icons.check_rounded)
                            : const Icon(
                                VetIcons.chevronRight,
                                color: VetColors.muted,
                              ),
                        onTap: page == 'Mi cuenta y clínicas'
                            ? widget.onAccount
                            : () => widget.onNavigate(page),
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

const _groupAccents = [
  VetColors.turquoise,
  VetColors.violet,
  VetColors.pink,
  VetColors.purple,
  VetColors.cyan,
  VetColors.lilac,
];

class CalculationMenu extends StatelessWidget {
  const CalculationMenu({
    super.key,
    required this.onNavigate,
    this.member,
    this.access,
    this.experience,
  });
  final ValueChanged<String> onNavigate;
  final ClinicMembership? member;
  final ModuleAccess? access;
  final ClinicExperience? experience;
  @override
  Widget build(BuildContext context) {
    final canDose =
        navigationAllowed('Cálculo rápido', member, access) &&
        (experience?.visible('Cálculo rápido') ?? true);
    final canAgentDose =
        canDose &&
        (member == null ||
            [ClinicRole.admin, ClinicRole.mvz].contains(member!.role));
    final canClinical =
        navigationAllowed('Cálculos clínicos', member, access) &&
        (experience?.visible('Cálculos clínicos') ?? true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            'Elige la operación que necesitas.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Text(
          'Fichas y fuentes',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (experience?.visible('Vademécum') ?? true)
          _CalculationChoice(
            icon: VetIcons.medicineBottle,
            title: 'Vademécum',
            description:
                'Consulta fichas de la app, compartidas con la clínica y personales.',
            onTap: () => onNavigate('Vademécum'),
          ),
        const SizedBox(height: 12),
        Text(
          'Calculadoras de dosis',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (canAgentDose)
          _CalculationChoice(
            icon: VetIcons.calculator,
            title: 'Dosis rápida',
            description:
                'Especie, fármaco y peso. Consulta la pauta y el resultado en mg o mL.',
            onTap: () => onNavigate('Consulta rápida de dosis'),
          ),
        if (canAgentDose)
          _CalculationChoice(
            icon: VetIcons.pills,
            title: 'Dosis por principio activo',
            description:
                'Elige la especie y el principio activo, compara fuentes y escribe el peso.',
            onTap: () => onNavigate('Dosis por principio activo'),
          ),
        if (canDose)
          _CalculationChoice(
            icon: VetIcons.medicineBottle,
            title: 'Cálculo de dosis avanzado',
            description:
                'Entrada manual con los datos de la pauta. También admite '
                'una pauta precargada del fabricante.',
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => const CommercialPackageDoseScreen(),
              ),
            ),
          ),
        const SizedBox(height: 12),
        Text(
          'Cálculos de dosis especializados',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (navigationAllowed('Operaciones de dosis', member, access) &&
            (experience?.visible('Operaciones de dosis') ?? true))
          _CalculationChoice(
            icon: VetIcons.syringe,
            title: 'Operaciones de dosis',
            description:
                'Regla de tres, concentración tras reconstitución, UI y conversión métrica con parámetros explícitos.',
            onTap: () => onNavigate('Operaciones de dosis'),
          ),
        if (canClinical) ...[
          const SizedBox(height: 12),
          Text(
            'Planes y monitoreo',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          _CalculationChoice(
            icon: VetIcons.flask,
            title: 'Cálculos clínicos',
            description:
                'Fluidos, CRI, protocolos y constantes por tipo de cálculo.',
            onTap: () => onNavigate('Cálculos clínicos'),
          ),
        ],
      ],
    );
  }
}

class _CalculationChoice extends StatelessWidget {
  const _CalculationChoice({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });
  final IconData icon;
  final String title, description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: VetCard(
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                VetIconBox(icon: icon, accent: VetColors.violet, size: 48),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(description, style: textTheme.bodySmall),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Icon(VetIcons.chevronRight, color: VetColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
