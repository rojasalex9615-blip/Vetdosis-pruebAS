import 'production_workspace.dart';
import 'apiary_harvest_screen.dart';
import 'production_pending_screen.dart';
import 'growth_panel.dart';
import '../../auth/domain/personal_profile_repository.dart';
import 'production_calculator_entries.dart';
import '../../aviculture/presentation/poultry_farm_screen.dart';
import '../../aviculture/domain/poultry_farm.dart';
import '../../aviculture/domain/rearing_project_repository.dart';
import '../../aviculture/presentation/pullet_rearing_screen.dart';
import 'package:flutter/material.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_neu_choice_strip.dart';
import '../../../core/widgets/contrast.dart';
import '../../../vet_ui/vet_theme.dart';
import 'porcino_panels.dart';
import 'aquaculture_panels.dart';
import 'semen_reference_screen.dart';
import '../../aviculture/presentation/aviculture_records_screen.dart';
import '../../aviculture/presentation/aviculture_screen.dart';
import '../../aviculture/presentation/broiler_screen.dart';
import '../../aviculture/presentation/layer_reference_screen.dart';
import '../../aviculture/presentation/poultry_index_screen.dart';
import '../../incubation/presentation/incubation_screen.dart';
import '../../auth/domain/clinic_membership.dart';
import '../../calculations/presentation/calculation_screen.dart';
import '../../calculations/presentation/reference_library_screen.dart';
import '../../calculations/data/reference_library_repository.dart';
import '../../core/domain/module_access.dart';
import '../../core/domain/navigation_access.dart';
import '../../../vet_ui/vet_icons.dart';
import '../domain/porcino_repository.dart';
import '../domain/production_farm.dart';
import '../domain/production_write_repository.dart';
import '../../reproduction/domain/gestation.dart';
import '../../reproduction/domain/gestation_write_repository.dart';
import '../../reproduction/presentation/gestation_panel.dart';
import '../domain/feed_inventory.dart';
import '../domain/feed_write_repository.dart';
import 'feed_inventory_panel.dart';
import '../domain/aquaculture_species.dart';
import '../domain/production_catalog.dart';
import '../domain/production_unit_repository.dart';
import 'production_units_screen.dart';
import 'production_units_summary.dart';
import 'production_dashboard.dart';

export '../domain/production_catalog.dart';

/// Catalog and existing local tools only. No farm records or operating limits
/// are created by selecting a species/activity.
class ProductionMenu extends StatefulWidget {
  const ProductionMenu({
    super.key,
    required this.onNavigate,
    this.member,
    this.profiles,
    this.isVisible,
    this.referenceLibrary,
    this.access,
    this.porcino,
    this.farm,
    this.farmWrite,
    this.gestation,
    this.gestationWrite,
    this.feed,
    this.feedWrite,
    this.units,
    this.rearingProjects,
    this.poultryFarms,
    this.initialSpecies,
    this.initialViewDashboard = false,
  });
  final ValueChanged<String> onNavigate;
  final ClinicMembership? member;
  final PersonalProfileRepository? profiles;
  final bool Function(String)? isVisible;
  final ReferenceLibraryRepository? referenceLibrary;
  final ModuleAccess? access;
  final PorcinoRepository? porcino;

  /// Datos reales de la granja para el Dashboard Pecuario.
  final ProductionFarmRepository? farm;

  /// Por donde se guardan lotes, registros y eventos de manejo.
  final ProductionWriteRepository? farmWrite;

  /// Gestaciones. La tabla es compartida con exoticos: una gestacion cuelga
  /// del paciente, no del modulo.
  final GestationRepository? gestation;
  final GestationWriteRepository? gestationWrite;
  final FeedInventoryRepository? feed;
  final FeedWriteRepository? feedWrite;

  /// Donde se guardan las unidades de produccion.
  ///
  /// Opcional: sin almacen la seccion de unidades no aparece, igual que el
  /// resto de la pantalla sigue funcionando sin sesion.
  final ProductionUnitRepository? units;
  final RearingProjectRepository? rearingProjects;
  final PoultryFarmRepository? poultryFarms;

  /// Especie con la que abrir directamente el detalle, si aplica.
  final String? initialSpecies;

  /// Si abre directo en la pestaña del Dashboard Pecuario Independiente.
  final bool initialViewDashboard;

  @override
  State<ProductionMenu> createState() => _ProductionMenuState();
}

class _ProductionMenuState extends State<ProductionMenu> {
  String? species, activity;
  String? _dashboardSpecies;
  final _selectedFarms = <(String, String, String), String>{};
  late int _viewMode; // 0: Catálogo, 1: Dashboard, 2: Reproducción, 3: Alimento

  @override
  void initState() {
    super.initState();
    _viewMode = widget.initialViewDashboard ? 1 : 0;
    species = widget.initialSpecies;
  }

  void _changeView(VoidCallback change) {
    setState(change);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignment: 0);
    });
  }

  bool allowed(String page) =>
      navigationAllowed(page, widget.member, widget.access) &&
      (widget.isVisible?.call(page) ?? true);

  Future<void> open(Widget screen) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
  }

  void _openCalculator(String type, String currentSpecies) {
    open(
      ProductionCalculatorModal(
        calcType: type,
        species: currentSpecies,
        fullScreen: true,
      ),
    );
  }

  void _openVademecum(String currentSpecies) {
    if (allowed('Vademécum')) widget.onNavigate('Vademécum');
  }

  void _openPrescription({
    required bool quantified,
    required String currentSpecies,
  }) {
    if (allowed('Receta')) widget.onNavigate('Receta');
  }

  void _showVitalsDialog(String currentSpecies) {
    if (allowed('Cálculos clínicos')) widget.onNavigate('Cálculos clínicos');
  }

  void _openDashboard() {
    _changeView(() {
      _dashboardSpecies = species ?? _dashboardSpecies;
      species = null;
      activity = null;
      _viewMode = 1;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (species == null) ...[
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: VetNeuChoiceStrip<int>(
            options: const [
              (0, 'Catálogo y Especies', VetIcons.paw, VetColors.brandSky),
              (1, 'Dashboard Pecuario', VetIcons.dashboard, VetColors.violet),
              (2, 'Reproducción', VetIcons.heart, VetColors.pink),
              (3, 'Alimento', VetIcons.feedBag, VetColors.mint),
            ],
            selected: _viewMode,
            onChanged: (value) => _changeView(() => _viewMode = value),
          ),
        ),
        if (_viewMode == 1)
          ProductionDashboard(
            profiles: widget.profiles,
            selectedFarms: _selectedFarms,
            poultryFarms: widget.poultryFarms,
            calculatorsVisible: allowed('Cálculos clínicos'),
            onOpenTools: (chosen) => _changeView(() {
              species = chosen;
              activity = null;
              _viewMode = 0;
            }),
            onNavigate: widget.onNavigate,
            member: widget.member,
            access: widget.access,
            units: widget.units,
            farm: widget.farm,
            farmWrite: widget.farmWrite,
            initialSpecies:
                _dashboardSpecies ?? widget.initialSpecies ?? 'Bovinos',
          )
        else if (_viewMode == 2)
          // La misma pantalla que abre exoticos: la gestacion no es de un
          // modulo, cuelga del paciente.
          GestationPanel(
            member: widget.member,
            repository: widget.gestation,
            writeRepository: widget.gestationWrite,
          )
        else if (_viewMode == 3)
          // El inventario de alimento solo vive aqui: en exoticos la racion
          // es individual y ya se anota en exotic_feedings.
          FeedInventoryPanel(
            member: widget.member,
            repository: widget.feed,
            writeRepository: widget.feedWrite,
          )
        else
          ..._speciesList(context),
      ] else
        ..._detail(context),
    ],
  );

  List<Widget> _speciesList(BuildContext context) => [
    Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        'Elige una especie o grupo. La clínica y tus permisos se conservan.',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ),
    // Acceso directo destacado al Dashboard Independiente
    VetCard(
      padding: const EdgeInsets.all(16),
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const VetIconBox(
                icon: VetIcons.dashboard,
                accent: VetColors.turquoise,
                size: 44,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Dashboard Independiente: Producción Pecuaria',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'Pulso financiero, curvas teóricas vs reales, mapa de naves y dosificación.',
                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          VetActionButton(
            label: 'Abrir Dashboard Pecuario Completo',
            icon: VetIcons.arrowForward,
            style: VetActionStyle.primary,
            onPressed: () => _changeView(() => _viewMode = 1),
          ),
        ],
      ),
    ),
    const SizedBox(height: 16),
    if (allowed('Cálculos clínicos')) ...[
      const VetSectionHeader(
        title: 'Calculadoras rápidas',
        subtitle: 'Sin elegir especie: por cabeza y lote, agua y alimento.',
      ),
      // En pantallas estrechas (320 dp) tres tiles en fila parten palabras
      // («Medicación»). El tile compartido no cambia: aquí se reparte en
      // 3/2/1 columnas según el ancho disponible.
      LayoutBuilder(
        builder: (context, constraints) {
          final tileMinWidth = 150.0 * MediaQuery.textScalerOf(context).scale(12) / 12;
          final width = constraints.maxWidth;
          final perRow = width >= tileMinWidth * 3
              ? 3
              : width >= tileMinWidth * 2
              ? 2
              : 1;
          const tools = [
            ('herd', 'Por cabeza y lote', VetIcons.cow, VetColors.violet),
            ('water', 'Medicación en agua', VetIcons.waves, VetColors.brandSky),
            ('feed', 'Medicación en alimento', VetIcons.feedBag, VetColors.mint),
          ];
          return Column(
            children: [
              for (var i = 0; i < tools.length; i += perRow)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (id, label, toolIcon, accent) in tools.sublist(
                      i,
                      (i + perRow).clamp(0, tools.length),
                    ))
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ProductionToolTile(
                            title: label,
                            subtitle: '',
                            icon: toolIcon,
                            accent: accent,
                            onTap: () => open(
                              CalculationScreen(
                                initialTool: id,
                                tools: productionCalculationTools,
                                title: 'Producción: $label',
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                ),
            ],
          );
        },
      ),
    ],
    if (widget.units case final ProductionUnitRepository almacen)
      if (widget.member case final ClinicMembership miembro) ...[
        const SizedBox(height: 20),
        ProductionUnitsSummary(
          key: ValueKey('units:${miembro.userId}:${miembro.clinicId}'),
          repository: almacen,
          userId: miembro.userId,
          clinicId: miembro.clinicId,
          visualFor: speciesVisual,
          onOpen: (unit) => open(
            ProductionUnitsScreen(
              repository: almacen,
              userId: miembro.userId,
              clinicId: miembro.clinicId,
              species: unit.species,
              activity: unit.activity,
            ),
          ),
        ),
      ],
    const SizedBox(height: 20),
    const VetSectionHeader(
      title: 'Especies',
      subtitle: 'Elige una especie o grupo para ver sus herramientas.',
    ),
    for (final entry in productionSpecies.entries)
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: _SpeciesCard(
          name: entry.key,
          summary: entry.value.join(' · '),
          badges: _speciesBadges(entry.key),
          onTap: () => _changeView(() {
            species = entry.key;
            activity = null;
          }),
        ),
      ),
  ];

  /// Las insignias de cada especie.
  ///
  /// La segunda sale de [codigosDeEspecie], no de una lista escrita a mano:
  /// si la especie esta en el catalogo productivo, ya se le pueden dar de
  /// alta lotes y capturar registros y eventos, y decir «en preparacion»
  /// seria mentir. Equinos, que no esta en el catalogo, es el unico caso en
  /// que la insignia gris sigue siendo cierta.
  List<Widget> _speciesBadges(String name) {
    final accent = speciesVisual(name).$2;
    Widget pill(String label) => _CapabilityPill(label: label, accent: accent);
    final enCatalogo = (codigosDeEspecie[name] ?? const []).isNotEmpty;
    final registros = enCatalogo
        ? pill('Lotes y registros productivos')
        : const VetStatusBadge(
            label: 'Registros en preparación',
            kind: VetBadgeKind.unverified,
          );
    return switch (name) {
      'Peces' => [pill('Calculadora de biomasa y ración'), registros],
      'Porcinos' => [pill('Calculadora de crecimiento y engorda'), registros],
      'Aves' => [
        pill('Capacidad e incubación según acceso'),
        pill('Parvadas y producción'),
      ],
      _ => [pill('Organización de actividades'), registros],
    };
  }

  List<ProductionEntry> _entries(String chosen, String? current) {
    final entries = <ProductionEntry>[];
    void action(
      String id,
      String title,
      ProductionArea area,
      VoidCallback callback, {
      String subtitle = '',
      IconData? icon,
    }) => entries.add(
      ProductionEntry(
        id: '$chosen/${current ?? ''}/$id',
        title: title,
        area: area,
        open: callback,
        icon:
            icon ??
            switch (id) {
              'ration' => VetIcons.feedBag,
              'fca' => VetIcons.balance,
              'density' => VetIcons.grid,
              'capacity' || 'facilities' => VetIcons.barn,
              'semen' => VetIcons.microscope,
              'water' => VetIcons.drop,
              'herd' => VetIcons.cow,
              'feed' => VetIcons.medicineBottle,
              'harvest' => VetIcons.hive,
              'broiler' => VetIcons.chicken,
              'rearing' => VetIcons.chick,
              'laying' => VetIcons.egg,
              'indices' => VetIcons.barChart,
              'incubation' => VetIcons.calendarClock,
              _ => null,
            },
        subtitle: subtitle,
      ),
    );
    void screen(
      String id,
      String title,
      Widget page, {
      ProductionArea area = ProductionArea.calculators,
      String subtitle = '',
      IconData? icon,
    }) => action(
      id,
      title,
      area,
      () => open(page),
      subtitle: subtitle,
      icon: icon,
    );
    void panel(String id, Widget child) {
      final reference =
          child is PorcinoReferenceCard ||
          child is PorcinoBiosecurityRefsPanel ||
          child is AquacultureSpeciesPanel;
      if (child is SizedBox || child is VetNotice) return;
      final title = child is AquacultureSpeciesPanel
          ? 'Referencias y alcance de acuicultura'
          : productionPanelTitle(child);
      if (activity == null &&
          (child is AquacultureSeedPanel ||
              child is AquacultureRationPanel ||
              child is AquacultureNitriteSaltPanel)) {
        action(
          id,
          title,
          ProductionArea.calculators,
          () => _chooseFish(id),
          icon: productionPanelIcon(child),
        );
        return;
      }
      screen(
        id,
        title,
        Scaffold(
          appBar: AppBar(title: Text('$chosen · $title')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (chosen == 'Porcinos')
                const VetNotice(
                  text:
                      'Referencia de clase sin validación externa independiente. Los valores de referencia no representan registros de tu granja ni metas de rendimiento.',
                ),
              child,
            ],
          ),
        ),
        icon: productionPanelIcon(child),
        area: child is PorcinoBandPlanPanel
            ? ProductionArea.records
            : reference
            ? ProductionArea.references
            : ProductionArea.calculators,
      );
    }

    if (current != null && allowed('Cálculos clínicos')) {
      if (chosen == 'Bovinos') {
        for (final pair in [
          ('ration', 'Calculadora de Ración'),
          ('fca', 'FCA / Conversión'),
          ('density', 'Densidad Animal'),
          ('capacity', 'Capacidad de Caseta/Nave'),
          ('semen', 'Dosis Seminales'),
        ]) {
          action(
            pair.$1,
            pair.$2,
            ProductionArea.calculators,
            () => _openCalculator(pair.$1, chosen),
          );
        }
        for (final pair in [
          ('herd', 'Por cabeza y lote'),
          ('water', 'Medicación en agua'),
          ('feed', 'Medicación en alimento'),
        ]) {
          screen(
            pair.$1,
            pair.$2,
            CalculationScreen(
              initialTool: pair.$1,
              tools: [pair.$1],
              title: 'Bovinos: ${pair.$2}',
            ),
          );
        }
        if (current != 'Atención individual') {
          panel(
            'growth',
            GrowthPanel(showCosts: allowed('Planeación financiera')),
          );
        }
      }
      if (chosen == 'Ovinos / caprinos') {
        panel(
          'growth',
          GrowthPanel(showCosts: allowed('Planeación financiera')),
        );
        action(
          'density',
          'Densidad del rebaño',
          ProductionArea.calculators,
          () => _openCalculator('density', current),
        );
        action(
          'capacity',
          'Capacidad según superficie y densidad capturada',
          ProductionArea.calculators,
          () => _openCalculator('capacity', current),
        );
        screen(
          'semen',
          'Evaluación seminal por especie',
          const SemenReferenceScreen(),
        );
      }
      if (chosen == 'Abejas') {
        screen(
          'harvest',
          'Rendimiento de cosecha del apiario',
          ApiaryHarvestScreen(showCosts: allowed('Planeación financiera')),
        );
      }
      if (chosen == 'Aves') {
        if (current == 'Postura') {
          screen(
            'rearing',
            'Crianza de pollitas · Bovans, Hy-Line y Lohmann',
            PulletRearingHub(
              member: widget.member,
              projects: widget.rearingProjects,
              farms: widget.poultryFarms,
            ),
          );
          screen(
            'facilities',
            'Capacidad e instalaciones avícolas',
            const AvicultureScreen(),
          );
          screen(
            'laying',
            'Postura: luz, huevos y calidad del huevo',
            const LayerReferenceScreen(),
          );
        }
        if (current == 'Engorda') {
          screen(
            'broiler',
            'Capacidad de pollo de engorda',
            const BroilerScreen(),
          );
        }
        if (current == 'Engorda' || current == 'Postura') {
          screen(
            'indices',
            'Índices productivos (engorda y postura)',
            const PoultryIndexScreen(),
          );
        }
        if (current == 'Reproducción e incubación') {
          screen(
            'incubation',
            'Abrir herramientas de incubación',
            const IncubationScreen(),
          );
        }
      }
      if (chosen == 'Peces') {
        final fish = FishSpecies.fromActivity(current);
        if (fish != null) {
          var i = 0;
          for (final p in aquaculturePanelsFor(fish)) {
            panel('aquaculture-${i++}', p);
          }
        }
      }
      if (chosen == 'Porcinos') {
        var i = 0;
        for (final p in porcinoPanelsFor(
          current,
          showCosts: allowed('Planeación financiera'),
          repository: widget.member == null ? null : widget.porcino,
          clinicId: widget.member?.clinicId,
        )) {
          panel('porcino-${i++}', p);
        }
      }
      if (chosen == 'Equinos' && current == 'Reproducción y crianza') {
        screen(
          'semen',
          'Evaluación seminal por especie',
          const SemenReferenceScreen(initialSpeciesId: 'caballo'),
        );
      }
    }
    if (chosen == 'Aves' && current == 'Postura') {
      screen(
        'farms',
        'Granjas, casetas y sanidad',
        PoultryFarmScreen(
          clinicId: widget.member?.clinicId,
          repository: widget.poultryFarms,
        ),
        area: ProductionArea.records,
        subtitle:
            'Compartido con el equipo autorizado; requiere servicio habilitado.',
      );
      screen(
        'flocks',
        'Parvadas, casetas y producción',
        AvicultureRecordsScreen(clinicId: widget.member?.clinicId),
        area: ProductionArea.records,
      );
      if (allowed('Cálculos clínicos')) {
        screen(
          'guides',
          'Guías oficiales Bovans, Hy-Line y Lohmann',
          PulletRearingHub(
            member: widget.member,
            projects: widget.rearingProjects,
            farms: widget.poultryFarms,
          ),
          area: ProductionArea.references,
        );
      }
    }
    action(
      'dashboard',
      'Registros Productivos',
      ProductionArea.records,
      _openDashboard,
      subtitle: 'Lotes, capturas y eventos reales de $chosen.',
    );
    if (widget.member case final member?) {
      if (widget.units case final repo? when current != null) {
        screen(
          'units',
          'Abrir unidades',
          ProductionUnitsScreen(
            repository: repo,
            userId: member.userId,
            clinicId: member.clinicId,
            species: chosen,
            activity: current,
          ),
          area: ProductionArea.records,
          subtitle: 'Guardado local en este dispositivo.',
        );
      }
      if (chosen != 'Abejas' && chosen != 'Peces' && chosen != 'Aves') {
        screen(
          'gestations',
          'Gestaciones y seguimiento reproductivo',
          Scaffold(
            appBar: AppBar(title: const Text('Gestaciones del espacio')),
            body: SingleChildScrollView(
              child: GestationPanel(
                member: member,
                repository: widget.gestation,
                writeRepository: widget.gestationWrite,
              ),
            ),
          ),
          area: ProductionArea.records,
          subtitle:
              'Registros por paciente del área de trabajo; sin filtro automático por especie.',
        );
      }
    }
    if (allowed('Receta')) {
      action(
        'prescription',
        'Receta del espacio',
        ProductionArea.records,
        () => _openPrescription(quantified: false, currentSpecies: chosen),
      );
    }
    for (final pair in [
      ('Pacientes individuales', 'Pacientes'),
      ('Agenda del espacio', 'Agenda'),
      ('Inventario del espacio', 'Inventario'),
    ]) {
      if (allowed(pair.$2)) {
        action(
          pair.$2,
          pair.$1,
          ProductionArea.records,
          () => widget.onNavigate(pair.$2),
          subtitle: 'Abre el área de trabajo completa; sin filtro por especie.',
        );
      }
    }
    if (allowed('Cálculos clínicos')) {
      action(
        'vitals',
        'Constantes Fisiológicas',
        ProductionArea.references,
        () => _showVitalsDialog(chosen),
      );
    }
    if (allowed('Vademécum')) {
      action(
        'drugs',
        'Vademécum Pecuario',
        ProductionArea.references,
        () => _openVademecum(chosen),
      );
    }
    screen(
      'pending',
      'Estado y pendientes de Producción',
      const ProductionPendingScreen(),
      area: ProductionArea.references,
    );
    return entries;
  }

  // Keep each tool's existing permissions, activity-specific inputs and favorite ID.
  List<ProductionEntry> _directory(String chosen) {
    final entries = _entries(chosen, activity);
    if (activity != null || !allowed('Cálculos clínicos')) return entries;
    final seen = <String>{};
    for (final option in productionSpecies[chosen]!) {
      for (final entry in _entries(chosen, option)) {
        if (entry.area != ProductionArea.calculators) continue;
        final id = entry.id.split('/').last;
        final specific =
            chosen == 'Porcinos' ||
            (chosen == 'Ovinos / caprinos' &&
                {'density', 'capacity'}.contains(id));
        if (!specific && !seen.add(id)) continue;
        entries.add(
          ProductionEntry(
            id: entry.id,
            title: entry.title,
            icon: entry.icon,
            area: entry.area,
            subtitle: specific || chosen == 'Aves' || chosen == 'Equinos'
                ? 'Actividad · $option'
                : entry.subtitle,
            open: entry.open,
          ),
        );
      }
    }
    return entries;
  }

  Future<void> _chooseFish(String id) async {
    final fish = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Especie de pez'),
        children: [
          for (final name in productionSpecies['Peces']!)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, name),
              child: Text(name),
            ),
        ],
      ),
    );
    if (!mounted || fish == null || species != 'Peces') return;
    setState(() => activity = fish);
    final tool = _entries(
      'Peces',
      fish,
    ).where((e) => e.id == 'Peces/$fish/$id').firstOrNull;
    tool?.open();
  }

  List<Widget> _detail(BuildContext context) {
    final chosen = species!, current = activity;
    final entries = _directory(chosen);
    return [
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          TextButton.icon(
            onPressed: () => _changeView(() {
              species = null;
              activity = null;
            }),
            icon: const Icon(VetIcons.arrowBack),
            label: const Text('Volver a especies'),
          ),
          TextButton(
            onPressed: _openDashboard,
            child: const Text('Ver en Dashboard'),
          ),
        ],
      ),
      Text(chosen, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          ChoiceChip(
            label: const Text('Todas'),
            selected: current == null,
            onSelected: (_) => _changeView(() => activity = null),
          ),
          for (final a in productionSpecies[chosen]!)
            ChoiceChip(
              label: Text(a),
              selected: a == current,
              onSelected: (_) => _changeView(() => activity = a),
            ),
        ],
      ),
      if (!allowed('Cálculos clínicos'))
        const VetNotice(
          text: 'Las calculadoras no están habilitadas para tu acceso actual.',
        ),
      ProductionWorkspace(
        scope: '$chosen/${current ?? ''}',
        userId: widget.member?.userId,
        clinicId: widget.member?.clinicId,
        entries: entries,
        notices: [
          'Los resultados de calculadoras son cálculos de sesión. Para guardar datos reales utiliza Registros.',
          if (chosen == 'Porcinos')
            'Las referencias porcinas de clase conservan su estado sin verificar; no son metas de rendimiento.',
          if (chosen == 'Ovinos / caprinos')
            'Densidad y capacidad usan los valores que capturas; no proponen cargas animales. La genealogía de progenitores sigue pendiente.',
          if (chosen == 'Abejas')
            'Rendimiento = cosecha ÷ colmenas productivas y cosecha ÷ días. No se incluyen metas biológicas ni dosis de tratamientos.',
        ],
      ),
      if (widget.referenceLibrary != null && widget.member != null)
        for (final section in ['fisiologia', 'laboratorio'])
          OutlinedButton.icon(
            icon: Icon(
              section == 'fisiologia' ? VetIcons.heartPulse : VetIcons.flask,
            ),
            label: Text(
              section == 'fisiologia'
                  ? 'Constantes y fisiología'
                  : 'Referencias de laboratorio',
            ),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => ReferenceLibraryScreen(
                  repository: widget.referenceLibrary!,
                  clinicId: widget.member!.clinicId,
                  initialSection: section,
                  initialSearch: switch (chosen) {
                    'Porcinos' => 'porcin',
                    'Bovinos' => 'bovin',
                    'Equinos' => 'equin',
                    'Ovinos' => 'ovin',
                    'Caprinos' => 'caprin',
                    'Aves' => 'aves',
                    'Peces' => 'acuicultura',
                    _ => chosen,
                  },
                ),
              ),
            ),
          ),
    ];
  }
}

/// Ícono y color de acento de cada especie, solo presentación.
(IconData, Color) speciesVisual(String name) => switch (name) {
  'Bovinos' => (VetIcons.cow, VetColors.turquoise),
  'Ovinos / caprinos' => (VetIcons.sheep, VetColors.violet),
  'Aves' => (VetIcons.chicken, VetColors.warning),
  'Peces' => (VetIcons.fish, VetColors.cyan),
  'Abejas' => (VetIcons.hive, VetColors.warning),
  'Porcinos' => (VetIcons.pig, VetColors.pink),
  'Equinos' => (VetIcons.horse, VetColors.purpleDeep),
  _ => (VetIcons.paw, VetColors.turquoise),
};

class _SpeciesCard extends StatelessWidget {
  const _SpeciesCard({
    required this.name,
    required this.summary,
    required this.badges,
    required this.onTap,
  });
  final String name, summary;
  final List<Widget> badges;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final (icon, accent) = speciesVisual(name);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: VetCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VetIconBox(key: ValueKey('production-species-plate-$name'), icon: icon, accent: accent, size: 52, softGlyphGlow: true, softPastel: true),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      VetBareIcon(icon: VetIcons.chevronRight, accent: accent, size: 27, glow: true),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    summary,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                  ),
                  if (badges.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(spacing: 6, runSpacing: 6, children: badges),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CapabilityPill extends StatelessWidget {
  const _CapabilityPill({required this.label, required this.accent});
  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final plate = Color.alphaBlend(accent.withValues(alpha: .18), surface);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: plate,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: .3)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: readableOn(accent, plate, objetivo: 4.5),
        ),
      ),
    );
  }
}
