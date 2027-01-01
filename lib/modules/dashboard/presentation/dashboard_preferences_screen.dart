import '../../../vet_ui/vet_theme.dart';
import '../../../vet_ui/clinical_panel.dart';
import '../../../vet_ui/record_typography.dart';
import '../../../core/widgets/brand_progress.dart';
import 'package:flutter/material.dart';

import '../../auth/domain/clinic_membership.dart';
import '../domain/dashboard_preferences.dart';

class DashboardModuleOption {
  const DashboardModuleOption(this.id, this.label, this.route);

  final String id;
  final String label;
  final String route;
}

/// Current Pequeñas-species Home shortcuts. Other work areas remain planned
/// until their own modules and access matrix are released.
const dashboardHomeModules = <DashboardModuleOption>[
  DashboardModuleOption('inventory', 'Inventario', 'Inventario'),
  DashboardModuleOption('patients', 'Pacientes', 'Pacientes'),
  DashboardModuleOption('prescriptions', 'Recetas', 'Receta'),
  DashboardModuleOption('agenda', 'Agenda', 'Agenda'),
  DashboardModuleOption('hospital', 'Hospital', 'Hospitalización'),
  DashboardModuleOption('cash', 'Caja', 'Caja'),
  DashboardModuleOption('forms', 'Formatos', 'Formatos'),
  DashboardModuleOption('statistics', 'Estadísticas', 'Estadísticas'),
  DashboardModuleOption(
    'clinical_calculations',
    'Cálculos clínicos',
    'Cálculos clínicos',
  ),
  DashboardModuleOption('scanner', 'Escáner', 'Escanear producto'),
];

/// Stable local preference scope; a role or work-area switch gets its own view.
String dashboardPreferencesScope(ClinicMembership member, String areaId) =>
    '${member.userId}:${member.clinicId}:${member.role.name}:$areaId';

/// Settings → Mi dashboard editor. The caller supplies only routes that have
/// already passed implementation, clinic-configuration and permission checks.
class DashboardPreferencesScreen extends StatefulWidget {
  const DashboardPreferencesScreen({
    super.key,
    required this.member,
    required this.areaId,
    required this.eligibleModules,
  });

  final ClinicMembership member;
  final String areaId;
  final List<DashboardModuleOption> eligibleModules;

  @override
  State<DashboardPreferencesScreen> createState() =>
      _DashboardPreferencesScreenState();
}

class _DashboardPreferencesScreenState
    extends State<DashboardPreferencesScreen> {
  final LocalDashboardPreferencesStore store = LocalDashboardPreferencesStore();
  late DashboardPreferences draft = DashboardPreferences.defaults(
    dashboardHomeModules.map((module) => module.id).toList(),
  );
  late List<String> order;
  bool loading = true;
  bool saving = false;
  bool loadFailed = false;
  String? message;

  Set<String> get eligibleIds =>
      widget.eligibleModules.map((module) => module.id).toSet();

  String get scope => dashboardPreferencesScope(widget.member, widget.areaId);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final next = await store.read(
        scope: scope,
        moduleIds: dashboardHomeModules.map((module) => module.id).toList(),
      );
      if (!mounted) return;
      setState(() {
        draft = next;
        order = [
          ...next.order.where(eligibleIds.contains),
          for (final module in widget.eligibleModules)
            if (!next.order.contains(module.id)) module.id,
        ];
        loading = false;
        loadFailed = false;
        message = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        order = widget.eligibleModules.map((module) => module.id).toList();
        loading = false;
        loadFailed = true;
        message =
            'No se pudieron cargar las preferencias guardadas. Reintenta la carga o restablece los valores iniciales antes de guardar.';
      });
    }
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
    if (next < 0 || next >= order.length || saving) return;
    setState(() {
      final value = order.removeAt(index);
      order.insert(next, value);
      _syncOrder();
    });
  }

  Future<void> _retryLoad() async {
    setState(() {
      loading = true;
      message = null;
    });
    await _load();
  }

  void _restore() {
    setState(() {
      loadFailed = false;
      draft = DashboardPreferences.defaults(
        dashboardHomeModules.map((module) => module.id).toList(),
      );
      order = widget.eligibleModules.map((module) => module.id).toList();
      message = 'Se restauraron los valores iniciales. Guarda para aplicarlos.';
    });
  }

  Future<void> _save() async {
    if (loading || saving || loadFailed) return;
    setState(() {
      saving = true;
      message = null;
    });
    try {
      await store.save(scope: scope, value: draft);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        setState(() {
          saving = false;
          message = error.toString().replaceFirst('Bad state: ', '');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final byId = {
      for (final module in widget.eligibleModules) module.id: module,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Mi dashboard')),
      body: loading
          ? const Center(child: PawProgress())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                Text('Organiza tus accesos', style: theme.textTheme.titleLarge),
                const SizedBox(height: 6),
                Text(
                  'Elige qué tarjetas aparecen en Inicio, marca favoritos y ajusta el orden. Solo se muestran módulos implementados, habilitados para la clínica y autorizados para tu función.',
                  style: context.recordDetail,
                ),
                const SizedBox(height: 8),
                Text(
                  'Estas preferencias son personales y se guardan en este dispositivo, separadas por usuario, clínica, función y área. No cambian el menú ni conceden permisos.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                if (widget.eligibleModules.isEmpty)
                  const Text(
                    'No hay módulos de Inicio elegibles con los permisos actuales.',
                  )
                else
                  for (var index = 0; index < order.length; index++)
                    ClinicalRecordCard(
                      key: ValueKey(order[index]),
                      accent: draft.favorites.contains(order[index])
                          ? VetColors.lilac
                          : null,
                      highlighted: draft.favorites.contains(order[index]),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              byId[order[index]]!.label,
                              style: context.recordTitle,
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: const Text('Mostrar en Inicio'),
                              value: !draft.hidden.contains(order[index]),
                              onChanged: saving
                                  ? null
                                  : (value) => setState(
                                      () => draft = draft.withVisibility(
                                        order[index],
                                        value,
                                      ),
                                    ),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  tooltip:
                                      draft.favorites.contains(order[index])
                                      ? 'Quitar de favoritos'
                                      : 'Marcar como favorito',
                                  onPressed: saving
                                      ? null
                                      : () => setState(
                                          () => draft = draft.withFavorite(
                                            order[index],
                                            !draft.favorites.contains(
                                              order[index],
                                            ),
                                          ),
                                        ),
                                  icon: Icon(
                                    draft.favorites.contains(order[index])
                                        ? Icons.star_rounded
                                        : Icons.star_outline_rounded,
                                    color:
                                        draft.favorites.contains(order[index])
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const Expanded(child: Text('Favorito')),
                                IconButton(
                                  tooltip: 'Mover arriba',
                                  onPressed: saving || index == 0
                                      ? null
                                      : () => _move(index, -1),
                                  icon: const Icon(Icons.arrow_upward_rounded),
                                ),
                                IconButton(
                                  tooltip: 'Mover abajo',
                                  onPressed: saving || index == order.length - 1
                                      ? null
                                      : () => _move(index, 1),
                                  icon: const Icon(
                                    Icons.arrow_downward_rounded,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                if (message != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    message!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
      bottomNavigationBar: loading
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (loadFailed)
                    TextButton.icon(
                      onPressed: saving || loading ? null : _retryLoad,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Reintentar carga'),
                    ),
                  TextButton.icon(
                    onPressed: saving ? null : _restore,
                    icon: const Icon(Icons.restart_alt_rounded),
                    label: const Text('Restablecer'),
                  ),
                  OutlinedButton(
                    onPressed: saving ? null : () => Navigator.pop(context),
                    child: const Text('Cancelar'),
                  ),
                  FilledButton.icon(
                    onPressed: saving || loadFailed ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: Text(saving ? 'Guardando...' : 'Guardar'),
                  ),
                ],
              ),
            ),
    );
  }
}
