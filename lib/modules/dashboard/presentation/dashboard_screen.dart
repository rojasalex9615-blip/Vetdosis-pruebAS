import '../../../core/widgets/glow_period_selector.dart';
import '../../../core/widgets/app_heading_scope.dart';
import '../../../core/widgets/accent_glow.dart';
import '../../../core/widgets/neu_identity.dart';
import '../../../core/widgets/neu_header_card.dart';
import 'home_pilot.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_format.dart';
import '../../../vet_ui/vet_theme.dart';
import '../../doses/domain/quantity.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/widgets/workspace_panel.dart';
import '../../clinic_experience/domain/clinic_experience.dart';
import '../domain/dashboard_preferences.dart';
import '../../core/domain/navigation_access.dart';
import '../../auth/domain/staff_labels.dart';
import '../../identity/domain/identity_repository.dart';
import '../../inventory/domain/inventory_models.dart';
import '../../hospital/application/hospital_alerts.dart';
import '../../prescribing/presentation/rx_entry_screen.dart';
import 'dashboard_view_model.dart';
import 'alert_preferences_panel.dart';
import 'statistics_screen.dart';
import '../../../vet_ui/vet_icons.dart';

class _DashboardHomeModule {
  const _DashboardHomeModule(this.id, this.label, this.route);

  final String id;
  final String label;
  final String route;
}

const _dashboardHomeModules = <_DashboardHomeModule>[
  _DashboardHomeModule('inventory', 'Inventario', 'Inventario'),
  _DashboardHomeModule('patients', 'Pacientes', 'Pacientes'),
  _DashboardHomeModule('prescriptions', 'Recetas', 'Receta'),
  _DashboardHomeModule('agenda', 'Agenda', 'Agenda'),
  _DashboardHomeModule('hospital', 'Hospital', 'Hospitalización'),
  _DashboardHomeModule('cash', 'Caja', 'Caja'),
  _DashboardHomeModule('forms', 'Formatos', 'Formatos'),
  _DashboardHomeModule('statistics', 'Estadísticas', 'Estadísticas'),
  _DashboardHomeModule('clinical_calculations', 'Cálculos clínicos', 'Cálculos clínicos'),
  _DashboardHomeModule('scanner', 'Escáner', 'Escanear producto'),
];

/// Inicio: resumen del espacio, accesos a los modulos y proximas citas.
///
/// Lo que muestra depende de los permisos de quien entra: cada bloque se
/// omite si su area no esta visible para esa persona.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.model,
    required this.onNavigate,
    this.offline = false,
    this.statisticsOnly = false,
    this.homePilot = false,
    this.alerts,
    this.isVisible,
    this.identity,
    this.experience,
    this.header,
    this.areaId = 'small',
  });
  final DashboardViewModel model;
  final ValueChanged<String> onNavigate;
  final bool offline, statisticsOnly, homePilot;
  final HospitalAlerts? alerts;
  final bool Function(String)? isVisible;
  final IdentityRepository? identity;
  final ClinicExperience? experience;

  /// Active work area used to isolate personal preferences. The shell should
  /// pass the selected branch area; small is the current beta default.
  final String areaId;

  /// Contenido opcional sobre el resumen (por ejemplo, el saludo de cumpleaños).
  final Widget? header;
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final DashboardViewModel model = widget.model;
  final search = TextEditingController();
  Timer? timer;
  bool openingCash = false;
  ViewPeriod activityPeriod = ViewPeriod.week;
  ViewPeriod appointmentsPeriod = ViewPeriod.today;
  final LocalDashboardPreferencesStore _preferencesStore =
      LocalDashboardPreferencesStore();
  DashboardPreferences _personalPreferences = DashboardPreferences.defaults(
    _dashboardHomeModules.map((module) => module.id).toList(),
  );
  bool _preferencesReady = false;
  String? _preferencesMessage;
  int _preferencesGeneration = 0;

  String? _scopeFor(DashboardScreen screen) {
    final member = screen.model.member;
    if (member == null) return null;
    return '${member.userId}:${member.clinicId}:${member.role.name}:${screen.areaId}';
  }

  String? get _preferenceScope => _scopeFor(widget);

  Future<void> _loadPersonalPreferences() async {
    final scope = _preferenceScope;
    final ticket = ++_preferencesGeneration;
    final ids = _dashboardHomeModules.map((module) => module.id).toList();
    if (scope == null) {
      if (mounted) {
        setState(() {
          _personalPreferences = DashboardPreferences.defaults(ids);
          _preferencesReady = true;
          _preferencesMessage = null;
        });
      }
      return;
    }
    try {
      final value = await _preferencesStore.read(scope: scope, moduleIds: ids);
      if (!mounted || ticket != _preferencesGeneration || _preferenceScope != scope) {
        return;
      }
      setState(() {
        _personalPreferences = value;
        _preferencesReady = true;
        _preferencesMessage = null;
      });
    } catch (_) {
      if (!mounted || ticket != _preferencesGeneration) return;
      setState(() {
        _personalPreferences = DashboardPreferences.defaults(ids);
        _preferencesReady = true;
        _preferencesMessage = 'No se pudieron cargar tus preferencias del Inicio.';
      });
    }
  }

  List<_DashboardHomeModule> get _availableHomeModules =>
      _dashboardHomeModules.where((module) => routeVisible(module.route)).toList();

  List<_DashboardHomeModule> get _orderedVisibleHomeModules {
    final available = {
      for (final module in _availableHomeModules) module.id: module,
    };
    final visibleIds = _personalPreferences.visibleOrder(available.keys);
    return [
      for (final id in visibleIds)
        if (available[id] != null) available[id]!,
    ];
  }

  Future<void> _openPersonalization() async {
    final scope = _preferenceScope;
    if (scope == null || !_preferencesReady) return;
    final eligible = _availableHomeModules;
    if (eligible.isEmpty) return;
    final result = await showModalBottomSheet<DashboardPreferences>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _DashboardPreferencesSheet(
        initial: _personalPreferences,
        modules: eligible,
        allModules: _dashboardHomeModules,
      ),
    );
    if (result == null || !mounted || _preferenceScope != scope) return;
    try {
      await _preferencesStore.save(scope: scope, value: result);
      if (!mounted || _preferenceScope != scope) return;
      setState(() {
        _personalPreferences = result;
        _preferencesMessage = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _preferencesMessage = 'No se pudieron guardar tus preferencias. No se aplicaron cambios.';
        });
      }
    }
  }

  /// Combines server-provided navigation access with clinic preferences.
  bool routeAuthorized(String page) =>
      navigationAllowed(page, model.member, model.moduleAccess);

  bool routeVisible(String page) =>
      routeAuthorized(page) && (widget.isVisible?.call(page) ?? true);

  void openPage(String page) {
    if (routeVisible(page)) widget.onNavigate(page);
  }

  @override
  void initState() {
    super.initState();
    model.load(offline: widget.offline);
    _loadPersonalPreferences();
    timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_scopeFor(oldWidget) != _scopeFor(widget)) {
      _preferencesReady = false;
      _preferencesMessage = null;
      _loadPersonalPreferences();
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    search.dispose();
    model.dispose();
    super.dispose();
  }

  String time(DateTime date) {
    final d = model.localTime(date);
    return '${VetFormat.date(DateTime(d.year, d.month, d.day))} · ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  /// Solo la hora, para la etiqueta de las citas de hoy.
  String hour(DateTime date) {
    final d = model.localTime(date);
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  // Una sola tabla de color por seccion, la de workspace_panel.dart, en vez
  // de esta copia local: la cuadricula de Inicio y el panel pintaban el mismo
  // modulo de colores distintos.
  Color sectionColor(String page) => sectionAccent(page);

  Widget panel(String title, String page, List<Widget> children) =>
      NeuHeaderCard(
        title: title,
        showHeader:
            !(widget.statisticsOnly &&
                AppHeadingScope.owns(context, {'Estadísticas'})),
        icon: sectionIcon(page),
        color: sectionColor(page),
        trailing: IconButton(
          tooltip: 'Abrir $title',
          onPressed: () => openPage(page),
          icon: const Icon(VetIcons.chevronRight),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      );
  Widget unavailable(String name, bool loaded, Widget content) =>
      model.errors[name] != null
      ? Text(model.errors[name]!)
      : loaded
      ? content
      : const VetEmptyState(
          text: 'Resumen no disponible.',
          icon: VetIcons.info,
        );
  Widget metrics(List<(String, String)> values) => LayoutBuilder(
    builder: (context, c) {
      final cols =
          c.maxWidth >= 330 && MediaQuery.textScalerOf(context).scale(1) < 1.4
          ? 2
          : 1;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final v in values)
            SizedBox(
              width: (c.maxWidth - 12 * (cols - 1)) / cols,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(v.$2, style: Theme.of(context).textTheme.titleMedium),
                    Text(v.$1, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
  String money(dynamic value) {
    try {
      return Money.parse('$value', signed: true).display;
    } catch (_) {
      return 'No disponible';
    }
  }

  List<Map<String, dynamic>> get periodAppointments {
    final now = model.localTime(model.now());
    final today = DateTime(now.year, now.month, now.day);
    final rows = model.rows(model.agenda, 'appointments').where((row) {
      final instant = model.starts(row);
      if (instant == null || row['state'] == 'cancelado') return false;
      final d = model.localTime(instant);
      return appointmentsPeriod.includes(
        DateTime(d.year, d.month, d.day),
        today,
      );
    }).toList();
    rows.sort(
      (a, b) => appointmentsPeriod == ViewPeriod.sixMonths
          ? model.starts(b)!.compareTo(model.starts(a)!)
          : model.starts(a)!.compareTo(model.starts(b)!),
    );
    return rows;
  }

  List<(String, int)>? get activity {
    if (model.member == null ||
        !model.canSummarize('agenda') ||
        !routeVisible('Agenda') ||
        model.agenda == null) {
      return null;
    }
    final local = model.localTime(model.now());
    final range = activityPeriod.window(
      DateTime(local.year, local.month, local.day),
    );
    const weekdays = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
    const months = [
      'Ene',
      'Feb',
      'Mar',
      'Abr',
      'May',
      'Jun',
      'Jul',
      'Ago',
      'Sep',
      'Oct',
      'Nov',
      'Dic',
    ];
    final buckets = <(String, DateTime, DateTime)>[];
    if (activityPeriod == ViewPeriod.sixMonths) {
      for (var i = 0; i < 6; i++) {
        final start = DateTime(range.start.year, range.start.month + i);
        buckets.add((
          months[start.month - 1],
          start,
          DateTime(start.year, start.month + 1),
        ));
      }
    } else if (activityPeriod == ViewPeriod.month) {
      for (
        var start = range.start;
        start.isBefore(range.end);
        start = DateTime(start.year, start.month, start.day + 7)
      ) {
        final after = DateTime(start.year, start.month, start.day + 7);
        final end = after.isAfter(range.end) ? range.end : after;
        buckets.add((
          '${start.day}–${end.subtract(const Duration(days: 1)).day}',
          start,
          end,
        ));
      }
    } else {
      for (
        var start = range.start;
        start.isBefore(range.end);
        start = DateTime(start.year, start.month, start.day + 1)
      ) {
        buckets.add((
          activityPeriod == ViewPeriod.today
              ? 'Hoy'
              : weekdays[start.weekday - 1],
          start,
          DateTime(start.year, start.month, start.day + 1),
        ));
      }
    }
    return [
      for (final bucket in buckets)
        (
          bucket.$1,
          model.rows(model.agenda, 'appointments').where((row) {
            final date = model.starts(row);
            if (date == null || row['state'] == 'cancelado') return false;
            final local = model.localTime(date);
            final wall = DateTime(local.year, local.month, local.day);
            return !wall.isBefore(bucket.$2) &&
                wall.isBefore(bucket.$3) &&
                !wall.isBefore(range.start) &&
                wall.isBefore(range.end);
          }).length,
        ),
    ];
  }

  List<(String, String, IconData, Color)> get summaryMetrics => [
    if (model.member != null &&
        model.canSeePatients &&
        routeVisible('Pacientes'))
      (
        'Pacientes',
        model.patientCount?.toString() ?? '—',
        VetIcons.paw,
        VetColors.turquoise,
      ),
    if (model.member != null &&
        model.canSummarize('agenda') &&
        routeVisible('Agenda'))
      (
        'Citas por venir',
        model.agenda == null ? '—' : '${model.upcoming.length}',
        VetIcons.calendar,
        VetColors.violet,
      ),
    if (model.member != null &&
        model.canSummarize('hospital') &&
        routeVisible('Hospitalización'))
      (
        'En hospital',
        model.ward == null ? '—' : '${model.ward!.stays.length}',
        VetIcons.hospital,
        VetColors.cyan,
      ),
    if (model.member != null &&
        !model.member!.isPersonal &&
        model.canSummarize('agenda') &&
        routeVisible('Pendientes del equipo'))
      (
        'Tareas visibles',
        model.agenda == null ? '—' : '${model.pendingTasks.length}',
        VetIcons.checkCircle,
        VetColors.lilac,
      ),
  ];

  Future<void> openCash() async {
    if (widget.offline ||
        model.member == null ||
        model.inventory == null ||
        model.stock == null ||
        model.busy ||
        openingCash) {
      return;
    }
    setState(() => openingCash = true);
    try {
      final saved = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => RxEntryScreen(
            title: 'Abrir turno de caja',
            fields: const [
              RxField(
                'opening',
                'Fondo inicial de efectivo MXN',
                required: true,
              ),
            ],
            submit: (data, op) async {
              try {
                await model.inventory!.write('inv_shift_open', {
                  'p_clinic': model.member!.clinicId,
                  'p_opening': Money.parse(data['opening']).decimal,
                  'p_operation': op,
                });
              } on FormatException {
                rethrow;
              } catch (_) {
                throw const FormatException(
                  'No se pudo abrir el turno. Actualiza y revisa conexión y permisos.',
                );
              }
            },
          ),
        ),
      );
      if (saved == true && mounted) await model.load(offline: widget.offline);
    } finally {
      if (mounted) setState(() => openingCash = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([model, ?widget.alerts]),
    builder: (context, _) {
      final m = model;
      final theme = Theme.of(context);
      final totals = m.dayTotals;
      final showHeading =
          !widget.homePilot &&
          !AppHeadingScope.owns(context, {
            widget.statisticsOnly ? 'Estadísticas' : 'Inicio',
          });
      final noteStyle = Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );
      final statisticsPanel = panel('Estadísticas', 'Estadísticas', [
        StatisticsPanel(
          model: model,
          statisticsOnly: widget.statisticsOnly,
          identity: widget.identity,
          experience: widget.experience,
        ),
      ]);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.header != null) ...[
            widget.header!,
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: showHeading
                    ? Text(
                        widget.statisticsOnly
                            ? 'Estadísticas de la clínica'
                            : 'Resumen de tu espacio',
                        style: Theme.of(context).textTheme.titleMedium,
                      )
                    : m.updated != null
                    ? Text(
                        'Última consulta: ${time(m.updated!)}',
                        style: noteStyle,
                      )
                    : const SizedBox.shrink(),
              ),
              IconButton(
                tooltip: 'Actualizar resumen',
                onPressed: m.busy
                    ? null
                    : () => m.load(offline: widget.offline),
                icon: const Icon(VetIcons.refresh),
              ),
            ],
          ),
          if (widget.offline)
            const Text('Sin conexión: reconecta para consultar los resúmenes.'),
          if (m.member == null)
            const Text(
              'Conecta tu cuenta y elige una clínica para consultar sus datos.',
            ),
          if (m.member != null &&
              m.moduleAccess != null &&
              m.moduleAccess!.modules.values.every((enabled) => !enabled))
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No tienes accesos habilitados a las áreas de este espacio. '
                'Revisa los permisos de tu cuenta con quien lo administra.',
              ),
            ),
          if (showHeading && m.updated != null)
            Text('Última consulta: ${time(m.updated!)}', style: noteStyle),
          if (m.busy) const LinearProgressIndicator(),
          if (widget.statisticsOnly && routeVisible('Estadísticas'))
            statisticsPanel,
          if (widget.homePilot && !widget.statisticsOnly) ...[
            const SizedBox(height: 16),
            HomeSummary(
              metrics: summaryMetrics,
              activity: activity,
              activityTitle: 'Citas consultadas · ${activityPeriod.label}',
              activitySelector: GlowPeriodSelector(
                value: activityPeriod,
                onChanged: (value) =>
                    setState(() => activityPeriod = value ?? ViewPeriod.week),
              ),
            ),
          ],
          if (!widget.homePilot &&
              !widget.statisticsOnly &&
              routeVisible('Estadísticas'))
            statisticsPanel,
          if (!widget.statisticsOnly) ...[
            const SizedBox(height: 16),
            if (widget.homePilot) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Módulos principales',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _preferencesReady && m.member != null
                        ? _openPersonalization
                        : null,
                    icon: const Icon(Icons.tune_rounded, size: 18),
                    label: const Text('Personalizar'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_orderedVisibleHomeModules.isEmpty)
                const Text('No hay módulos de Inicio disponibles con los permisos actuales.')
              else
                HomeModuleGrid(
                  actions: [
                    for (final module in _orderedVisibleHomeModules)
                      (module.label, module.route),
                  ],
                  favorites: {
                    for (final module in _orderedVisibleHomeModules)
                      if (_personalPreferences.favorites.contains(module.id))
                        module.route,
                  },
                  // Solo datos ya consultados; si aun no llegaron, el modulo
                  // se queda con su pista en vez de mostrar un cero falso.
                  details: {
                    'Inventario': m.stock == null
                        ? 'Productos y lotes'
                        : '${m.products.length} artículos',
                    'Pacientes': m.patientCount == null || !m.canSeePatients
                        ? 'Expedientes'
                        : '${m.patientCount} registrados',
                    'Receta': 'Emitir y consultar',
                    'Agenda': m.agenda == null || !m.canSummarize('agenda')
                        ? 'Citas y recordatorios'
                        : '${m.upcoming.length} por venir',
                    'Hospitalización':
                        m.ward == null || !m.canSummarize('hospital')
                        ? 'Pacientes internados'
                        : '${m.ward!.stays.length} internados',
                    'Caja': 'Ventas y cierre del día',
                  },
                  onNavigate: openPage,
                ),
              if (_preferencesMessage != null) ...[
                const SizedBox(height: 8),
                Text(
                  _preferencesMessage!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 16),
            ] else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final action in <(String, String)>[
                    ('Inventario', 'Inventario'),
                    ('Estadísticas', 'Estadísticas'),
                    ('Recetas', 'Receta'),
                    ('Formatos', 'Formatos'),
                    ('Pacientes', 'Pacientes'),
                    ('Agenda', 'Agenda'),
                    ('Hospitalización', 'Hospitalización'),
                    ('Cálculos clínicos', 'Cálculos clínicos'),
                    ('Escáner', 'Escanear producto'),
                    ('Caja', 'Caja'),
                  ])
                    if (routeVisible(action.$2))
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.sizeOf(context).width - 48,
                        ),
                        child: VetActionButton(
                          label: action.$1,
                          icon: sectionIcon(action.$2),
                          style: VetActionStyle.neutral,
                          onPressed: () => openPage(action.$2),
                        ),
                      ),
                ],
              ),
            if (widget.homePilot && routeVisible('Estadísticas'))
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: VetCard(
                  padding: EdgeInsets.zero,
                  child: Theme(
                    data: Theme.of(
                      context,
                    ).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      shape: const Border(),
                      collapsedShape: const Border(),
                      leading: const Icon(VetIcons.barChart, size: 20),
                      title: const Text(
                        'Ver estadísticas',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          child: statisticsPanel,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (routeAuthorized('Hospitalización') ||
                routeVisible('Agenda') ||
                routeVisible('Inventario'))
              panel(
                'Alertas y recordatorios',
                routeAuthorized('Hospitalización')
                    ? 'Hospitalización'
                    : routeVisible('Agenda')
                    ? 'Agenda'
                    : 'Inventario',
                [
                  if (m.canSummarize('hospital') &&
                      routeAuthorized('Hospitalización'))
                    unavailable(
                      'Hospitalización',
                      m.ward != null,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          VetDataRow(
                            label: 'Dosis con horario cumplido',
                            value: '${m.overdue.length}',
                            icon: VetIcons.clock,
                            valueColor: m.overdue.isEmpty
                                ? VetColors.success
                                : VetColors.danger,
                            emphasized: true,
                            compactValue: true,
                          ),
                          if (m.overdue.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                'Al día · no hay dosis retrasadas',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: VetColors.success,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          for (final t in m.overdue.take(3))
                            ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              leading: const Icon(
                                VetIcons.clock,
                                size: 18,
                                color: VetColors.danger,
                              ),
                              title: Text(
                                '${m.patient(t)} · ${t.label}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Text(
                                'Horario: ${time(m.effectiveTime(t))}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: const Icon(
                                VetIcons.chevronRight,
                                size: 16,
                              ),
                              onTap: () => openPage('Hospitalización'),
                            ),
                        ],
                      ),
                    ),
                  if (m.canSummarize('inventory') &&
                      routeVisible('Inventario') &&
                      widget.alerts?.stockWarnings != false)
                    unavailable(
                      'Inventario',
                      m.stock != null,
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          VetDataRow(
                            label: 'Productos con stock en el mínimo',
                            value: '${m.lowStock.length}',
                            icon: VetIcons.box,
                            valueColor: m.lowStock.isEmpty
                                ? VetColors.success
                                : VetColors.warning,
                            emphasized: true,
                            compactValue: true,
                          ),
                          if (m.lowStock.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                'Stock en niveles óptimos',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: VetColors.success,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          for (final p in m.lowStock.take(3))
                            ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              leading: const Icon(
                                VetIcons.alertOctagon,
                                size: 18,
                                color: VetColors.warning,
                              ),
                              title: Text(
                                '${p['nombre']}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                ),
                              ),
                              subtitle: Text(
                                'Disponible: ${p['available_stock']} · mínimo ${p['stock_minimo']}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              trailing: const Icon(
                                VetIcons.chevronRight,
                                size: 16,
                              ),
                              onTap: () => openPage('Inventario'),
                            ),
                        ],
                      ),
                    ),
                  if (m.canSummarize('hospital') &&
                      routeAuthorized('Hospitalización') &&
                      (widget.alerts?.leadMinutes ?? 0) > 0)
                    for (final t
                        in m.nextDoses
                            .where(
                              (t) =>
                                  m.effectiveTime(t).difference(m.now()) <=
                                  Duration(minutes: widget.alerts!.leadMinutes),
                            )
                            .take(3))
                      ListTile(
                        title: Text(
                          'Próxima dosis · ${m.patient(t)} · ${t.label}',
                        ),
                        subtitle: Text(time(m.effectiveTime(t))),
                        onTap: () => openPage('Hospitalización'),
                      ),
                ],
              ),
            // Settings for alarms already on this device remain reachable even
            // when a clinic hides the hospital navigation shortcut.
            if (widget.alerts != null && routeAuthorized('Hospitalización'))
              ExpansionTile(
                title: const Text('Configurar avisos en este dispositivo'),
                children: [
                  AlertPreferencesPanel(
                    alerts: widget.alerts,
                    onUpdated: () async {
                      final a = widget.alerts;
                      if (a?.scope != null && m.ward != null) {
                        await a!.reconcile(
                          '${m.member!.userId}:${m.member!.clinicId}:${m.member!.role.name}',
                          m.ward!.tasks,
                        );
                      }
                    },
                  ),
                ],
              ),
            if (m.canSummarize('agenda') && routeVisible('Agenda')) ...[
              panel('Citas del periodo', 'Agenda', [
                GlowPeriodSelector(
                  value: appointmentsPeriod,
                  onChanged: (value) => setState(
                    () => appointmentsPeriod = value ?? ViewPeriod.today,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  m.clinicTimezone == null
                      ? 'Día y horas del teléfono'
                      : VetFormat.timezone(m.clinicTimezone),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                unavailable(
                  'Agenda',
                  m.agenda != null,
                  Column(
                    children: [
                      if (periodAppointments.isEmpty)
                        const VetEmptyState(
                          text:
                              'No hay citas en los datos consultados de este periodo.',
                          icon: VetIcons.calendar,
                        ),
                      for (final a in periodAppointments.take(4))
                        HomeAppointmentRow(
                          title: '${a['patient_name']}',
                          subtitle: '${time(m.starts(a)!)} · ${a['kind']}',
                          tag: hour(m.starts(a)!),
                          color: sectionColor('Agenda'),
                          onTap: () => openPage('Agenda'),
                        ),
                      if (periodAppointments.length > 4)
                        Text(
                          '4 de ${periodAppointments.length} citas; abre Agenda para verlas todas.',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
              ]),
            ],
            if (m.canSummarize('inventory') &&
                (routeVisible('Inventario') || routeVisible('Caja'))) ...[
              if (routeVisible('Inventario'))
                panel('Inventario', 'Inventario', [
                  unavailable(
                    'Inventario',
                    m.stock != null,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '${m.products.length} artículos activos · ${m.lowStock.length} por revisar',
                          style: noteStyle,
                        ),
                        if (m.canSeeClinicSales && routeVisible('Caja'))
                          metrics([
                            (
                              'Valor a costo',
                              m.valueAtCost?.display ?? 'No disponible',
                            ),
                            (
                              'Valor a venta',
                              m.valueAtSale?.display ?? 'No disponible',
                            ),
                            (
                              'Margen potencial',
                              m.potentialMargin?.display ?? 'No disponible',
                            ),
                          ]),
                        const SizedBox(height: 12),
                        Text(
                          'Existencias disponibles por unidad',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        if (m.stockByUnit == null)
                          Text(
                            'Existencias por unidad no disponibles.',
                            style: noteStyle,
                          ),
                        for (final e
                            in (m.stockByUnit ?? <String, Quantity>{}).entries)
                          Text(
                            '${e.value.display()} ${e.key == 'unidad' && e.value.compareTo(Quantity.parse('1')) != 0 ? 'unidades' : e.key}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        const SizedBox(height: 8),
                        Text('No incluye lotes caducados.', style: noteStyle),
                        const SizedBox(height: 8),
                        Text(
                          'Margen potencial antes de comisiones y gastos; no es utilidad neta.',
                          style: noteStyle,
                        ),
                        const SizedBox(height: 20),
                        TextField(
                          controller: search,
                          decoration: const InputDecoration(
                            labelText: 'Buscar producto por nombre o código',
                            hintText: 'Nombre o código',
                            prefixIcon: Icon(VetIcons.search),
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                        if (search.text.trim().isNotEmpty)
                          for (final p
                              in m.products
                                  .where(
                                    (p) =>
                                        '${p['nombre']} ${p['codigo_barras'] ?? ''}'
                                            .toLowerCase()
                                            .contains(
                                              search.text.trim().toLowerCase(),
                                            ),
                                  )
                                  .take(5))
                            ListTile(
                              title: Text('${p['nombre']}'),
                              subtitle: Text(
                                'Disponible: ${p['available_stock']} ${p['stock_unit']}',
                              ),
                              onTap: () => openPage('Inventario'),
                            ),
                      ],
                    ),
                  ),
                ]),
              if (routeVisible('Caja'))
                panel('Caja del turno', 'Caja', [
                  unavailable(
                    'Inventario',
                    m.stock != null,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (m.ownShift == null) ...[
                          Row(
                            children: [
                              Icon(
                                VetIcons.lockOpen,
                                size: 18,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Caja cerrada',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Captura el fondo inicial al abrir el turno.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: widget.offline || m.busy || openingCash
                                ? null
                                : openCash,
                            icon: const Icon(VetIcons.lockOpen),
                            label: const Text('Abrir caja'),
                          ),
                        ] else ...[
                          Row(
                            children: [
                              Icon(
                                Icons.check_circle,
                                size: 18,
                                color: VetColors.successOn(context),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Caja abierta',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Fondo inicial',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                              letterSpacing: .8,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            money(m.ownShift!['opening_cash']),
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              // onSurface y no la tinta clara: en el tema
                              // oscuro el importe quedaría invisible.
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: () => openPage('Caja'),
                            child: const Text('Venta o revisión del turno'),
                          ),
                        ],
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Divider(height: 1),
                        ),
                        Text(
                          'ÚLTIMOS CORTES',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        ),
                        if (m.recentCuts.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'No hay cortes cerrados en los datos consultados.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        for (final sh in m.recentCuts)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              'Cierre: ${time(DateTime.parse(sh['closed_at']))}',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              'Contado: ${money(sh['counted_cash'])}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            onTap: () => openPage('Caja'),
                          ),
                      ],
                    ),
                  ),
                ]),
              if (m.canSeeClinicSales && routeVisible('Caja'))
                panel('Ventas de hoy', 'Caja', [
                  unavailable(
                    'Inventario',
                    totals != null,
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Día de la clínica: ${m.stock?['today'] ?? 'no disponible'}',
                        ),
                        metrics([
                          ('Ventas menos reversos', money(totals?['gross'])),
                          (
                            'Margen tras costos y comisiones',
                            money(totals?['margin']),
                          ),
                          (
                            'Resultado con gastos capturados',
                            money(totals?['recorded_net']),
                          ),
                        ]),
                        metrics([
                          (
                            'Ventas vigentes del día',
                            totals?['sale_count'] is int
                                ? '${totals!['sale_count']}'
                                : 'No disponible',
                          ),
                          (
                            'Ticket promedio de ventas vigentes',
                            totals?['average_ticket'] == null
                                ? 'No disponible'
                                : money(totals!['average_ticket']),
                          ),
                        ]),
                        for (final entry in [
                          ('Efectivo', 'cash'),
                          ('Tarjeta', 'card'),
                          ('Transferencia', 'transfer'),
                        ])
                          ListTile(
                            title: Text(entry.$1),
                            trailing: Text(money(totals?[entry.$2])),
                          ),
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'Importes netos de reversos. No acreditan que estén incluidos todos los gastos ni costos pendientes.',
                            style: TextStyle(
                              fontSize: 12,
                              color: VetColors.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ]),
            ],
            if (m.canSummarize('hospital') &&
                routeAuthorized('Hospitalización'))
              panel('Próximas dosis', 'Hospitalización', [
                unavailable(
                  'Hospitalización',
                  m.ward != null,
                  Column(
                    children: [
                      if (m.nextDoses.isEmpty)
                        const VetEmptyState(
                          text:
                              'No hay dosis futuras pendientes en los datos consultados.',
                          icon: VetIcons.pills,
                        ),
                      for (final t in m.nextDoses.take(5))
                        ListTile(
                          title: Text('${m.patient(t)} · ${t.label}'),
                          subtitle: Text(time(m.effectiveTime(t))),
                          onTap: () => openPage('Hospitalización'),
                        ),
                    ],
                  ),
                ),
              ]),
            if (m.member != null &&
                m.commissions != null &&
                routeVisible('Servicios'))
              panel('Mis comisiones', 'Servicios', [
                VetDataRow(
                  label: 'Saldo pendiente de liquidar',
                  value: money(m.ownCommission?['amount'] ?? '0'),
                  icon: VetIcons.coins,
                  emphasized: true,
                ),
                if (m.commissions?['schedule'] is Map)
                  VetDataRow(
                    label: 'Próximo pago',
                    value: VetFormat.dateFromIso(
                      (m.commissions!['schedule'] as Map)['next_pay_on'],
                    ),
                    icon: VetIcons.calendar,
                  ),
                const VetNote(
                  text:
                      'El porcentaje se configura por servicio. Solo cuentan ventas vigentes.',
                  divider: true,
                ),
              ]),
            if (m.member?.isPersonal == false &&
                m.attendanceWeek != null &&
                routeVisible('Control de asistencia'))
              panel('Puntualidad y asistencia', 'Control de asistencia', [
                if (m.attendanceWeek!['week_summary'] is Map) ...[
                  () {
                    final s = m.attendanceWeek!['week_summary'] as Map;
                    final configured = s['configured'] == true;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        VetDataRow(
                          label: 'Semana desde',
                          value: VetFormat.dateFromIso(s['week_start']),
                          icon: VetIcons.calendar,
                        ),
                        VetDataRow(
                          label: 'Asistencias registradas',
                          value: '${s['attended'] ?? 0}',
                          icon: VetIcons.checkCircle,
                          emphasized: true,
                        ),
                        if (configured) ...[
                          VetDataRow(
                            label: 'A tiempo',
                            value: '${s['on_time'] ?? 0}',
                            valueColor: VetColors.success,
                          ),
                          VetDataRow(
                            label: 'Retrasos',
                            value: '${s['late'] ?? 0}',
                            valueColor: VetColors.warning,
                          ),
                        ] else
                          const VetNote(
                            text:
                                'La clínica aún no configuró un horario para medir retrasos.',
                          ),
                        const VetNote(
                          text:
                              'Administración ve el total del equipo; cada integrante ve sus propios registros.',
                          icon: VetIcons.info,
                          divider: true,
                        ),
                      ],
                    );
                  }(),
                ],
              ]),
            if (m.canShowTeamPanel('tasks') &&
                routeVisible('Pendientes del equipo'))
              panel('Tareas de hoy', 'Pendientes del equipo', [
                unavailable(
                  'Agenda',
                  m.agenda != null,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (m.todayTasks.isEmpty)
                        const VetEmptyState(
                          text: 'No hay tareas programadas para hoy.',
                          icon: VetIcons.clipboardList,
                        ),
                      for (final t in m.todayTasks.take(4))
                        ListTile(
                          title: Text('${t['title']} · ${t['priority']}'),
                          subtitle: Text(
                            t['assigned_to'] == null
                                ? 'Para el equipo'
                                : staffLabel(
                                    '${t['assigned_to']}',
                                    m.rows(m.agenda, 'people'),
                                  ),
                          ),
                          onTap: () => openPage('Pendientes del equipo'),
                        ),
                      TextButton(
                        onPressed: () => openPage('Pendientes del equipo'),
                        child: const Text('Crear o revisar pendientes'),
                      ),
                    ],
                  ),
                ),
              ]),
            if (m.canShowTeamPanel('messages') &&
                routeVisible('Anuncios y avisos'))
              panel('Anuncios y avisos', 'Anuncios y avisos', [
                unavailable(
                  'Agenda',
                  m.agenda != null,
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (m.notices.isEmpty)
                        const VetEmptyState(
                          text: 'No hay avisos recientes.',
                          icon: VetIcons.bell,
                        ),
                      for (final msg in m.notices)
                        ListTile(
                          title: Text('${msg['category']} · ${msg['body']}'),
                          subtitle: Text(
                            '${staffLabel('${msg['author_id']}', m.rows(m.agenda, 'people'))} · ${time(DateTime.parse(msg['created_at']))}',
                          ),
                        ),
                      TextButton(
                        onPressed: () => openPage('Anuncios y avisos'),
                        child: const Text('Ver avisos'),
                      ),
                    ],
                  ),
                ),
              ]),
          ],
          const SizedBox(height: 16),
        ],
      );
    },
  );
}

/// Botón en cápsula simétrica de 2x2 para las acciones rápidas del Inicio
/// (Formatos, Estadísticas, Cálculos clínicos, Escáner), con relieve neu
/// suave y tonalidad lavanda armónica.
class _DashboardActionCapsule extends StatelessWidget {
  const _DashboardActionCapsule({
    required this.label,
    required this.page,
    required this.onTap,
  });

  final String label;
  final String page;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final neu = theme.extension<WorkspaceStyle>()?.neumorphic == true;
    final accent = sectionAccent(page);

    final vivid = vividAccent(accent);
    // Color de panel claro u oscuro con relieve neu y sin el morado anterior
    final surface = dark
        ? VetColors.darkSurface
        : (neu ? neuBackground : VetColors.surface);

    final textColor = dark ? const Color(0xFFE2E5EE) : const Color(0xFF1E2638);

    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(24),
        boxShadow: neu ? neuShadows(dark, depth: 0.65) : null,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(surface, Colors.white, dark ? 0.04 : 0.45)!,
            surface,
          ],
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(sectionIcon(page), size: 20, color: vivid),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: textColor,
                      letterSpacing: 0.1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}


/// Editor de preferencias personales. Solo recibe módulos que ya superaron
/// los filtros de disponibilidad, clínica y autorización del usuario.
class _DashboardPreferencesSheet extends StatefulWidget {
  const _DashboardPreferencesSheet({
    required this.initial,
    required this.modules,
    required this.allModules,
  });

  final DashboardPreferences initial;
  final List<_DashboardHomeModule> modules;
  final List<_DashboardHomeModule> allModules;

  @override
  State<_DashboardPreferencesSheet> createState() =>
      _DashboardPreferencesSheetState();
}

class _DashboardPreferencesSheetState
    extends State<_DashboardPreferencesSheet> {
  late DashboardPreferences draft = widget.initial;
  late List<String> order;

  Set<String> get eligibleIds => widget.modules.map((module) => module.id).toSet();

  @override
  void initState() {
    super.initState();
    final eligible = eligibleIds;
    order = [
      ...draft.order.where(eligible.contains),
      for (final module in widget.modules)
        if (!draft.order.contains(module.id)) module.id,
    ];
  }

  void _syncOrder() {
    final eligible = eligibleIds;
    var index = 0;
    final merged = <String>[];
    for (final id in draft.order) {
      if (eligible.contains(id)) {
        if (index < order.length) {
          merged.add(order[index++]);
        } else {
          merged.add(id);
        }
      } else {
        merged.add(id);
      }
    }
    while (index < order.length) {
      merged.add(order[index++]);
    }
    draft = draft.withOrder(merged);
  }

  void _move(int index, int delta) {
    final next = index + delta;
    if (next < 0 || next >= order.length) return;
    setState(() {
      final value = order.removeAt(index);
      order.insert(next, value);
      _syncOrder();
    });
  }

  void _restore() {
    setState(() {
      draft = DashboardPreferences.defaults(
        widget.allModules.map((module) => module.id).toList(),
      );
      order = widget.modules.map((module) => module.id).toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final byId = {for (final module in widget.modules) module.id: module};
    return FractionallySizedBox(
      heightFactor: .9,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Personalizar Inicio',
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                'Ordena tus accesos y marca favoritos. Solo aparecen módulos habilitados para tu cuenta; ocultar una tarjeta no cambia el menú ni tus permisos.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Text(
                'Se guarda en este dispositivo y se separa por usuario, clínica, función y área.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  itemCount: order.length,
                  itemBuilder: (context, index) {
                    final id = order[index];
                    final module = byId[id]!;
                    final favorite = draft.favorites.contains(id);
                    return Card(
                      key: ValueKey(id),
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              module.label,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: const Text('Mostrar en Inicio'),
                              value: !draft.hidden.contains(id),
                              onChanged: (value) => setState(
                                () => draft = draft.withVisibility(id, value),
                              ),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  tooltip: favorite
                                      ? 'Quitar de favoritos'
                                      : 'Marcar como favorito',
                                  onPressed: () => setState(
                                    () => draft = draft.withFavorite(id, !favorite),
                                  ),
                                  icon: Icon(
                                    favorite
                                        ? Icons.star_rounded
                                        : Icons.star_outline_rounded,
                                    color: favorite
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const Text('Favorito'),
                                const Spacer(),
                                IconButton(
                                  tooltip: 'Mover arriba',
                                  onPressed: index == 0 ? null : () => _move(index, -1),
                                  icon: const Icon(Icons.arrow_upward_rounded),
                                ),
                                IconButton(
                                  tooltip: 'Mover abajo',
                                  onPressed: index == order.length - 1
                                      ? null
                                      : () => _move(index, 1),
                                  icon: const Icon(Icons.arrow_downward_rounded),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: _restore,
                    icon: const Icon(Icons.restart_alt_rounded),
                    label: const Text('Restablecer'),
                  ),
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancelar'),
                  ),
                  FilledButton.icon(
                    onPressed: () => Navigator.pop(context, draft),
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Guardar'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
