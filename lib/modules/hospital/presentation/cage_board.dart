import 'package:flutter/material.dart';
import '../../../core/widgets/species_icons.dart';
import '../../../vet_ui/vet_icons.dart';
import '../domain/hospital_models.dart';

/// One tile per visible stay. A missing stay is not evidence of an empty cage.
class CageBoard extends StatelessWidget {
  const CageBoard({
    super.key,
    required this.stays,
    required this.snapshot,
    required this.pending,
    required this.now,
    required this.onOpen,
  });
  final List<HospitalStay> stays;
  final HospitalSnapshot snapshot;
  final Map<String, List<HospitalTask>> pending;
  final DateTime now;
  final ValueChanged<HospitalStay> onOpen;

  @override
  Widget build(BuildContext context) {
    final isolated = {
      for (final i in snapshot.isolations)
        if (i.active) i.stayId,
    };
    final exposed = {
      for (final area in snapshot.isolationAreas)
        if (!area.ready) area.stayId,
    };
    return LayoutBuilder(
      builder: (context, bounds) {
        final width = MediaQuery.textScalerOf(context).scale(16) > 20
            ? 380
            : 270;
        final count = ((bounds.maxWidth + 12) / (width + 12)).floor().clamp(
          1,
          3,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Estancias activas · ${stays.length}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text('Pendientes de la fecha seleccionada · hora local'),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final stay in stays)
                  SizedBox(
                    width: (bounds.maxWidth - (count - 1) * 12) / count,
                    child: tile(
                      context,
                      stay,
                      isolated.contains(stay.id),
                      exposed.contains(stay.id),
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget tile(
    BuildContext context,
    HospitalStay stay,
    bool isolation,
    bool cleaning,
  ) {
    final tasks = pending[stay.id] ?? const <HospitalTask>[];
    final urgent = tasks
        .where(
          (t) => const {
            TaskUrgency.escalated,
            TaskUrgency.due,
          }.contains(t.urgency(now)),
        )
        .length;
    final upcoming =
        tasks.where((t) => t.urgency(now) == TaskUrgency.scheduled).toList()
          ..sort((a, b) => a.dueAt.compareTo(b.dueAt));
    final paused = tasks
        .where((t) => t.urgency(now) == TaskUrgency.snoozed)
        .length;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final alert = urgent > 0 || isolation || cleaning;
    final accent = alert ? colors.error : colors.primary;
    final name = stay.cage.trim().isEmpty
        ? 'Sin asignar'
        : 'Jaula ${stay.cageLabel}';
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: accent.withValues(alpha: alert ? .7 : .3)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('stay-${stay.id}'),
        onTap: () => onOpen(stay),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: accent.withValues(alpha: .09),
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Icon(
                    indicatedSpeciesIcons([stay.species]).firstOrNull?.$2 ??
                        VetIcons.paw,
                    color: accent,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(name, style: theme.textTheme.titleMedium),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(stay.patientName, style: theme.textTheme.titleLarge),
                  Text(stay.species),
                  if (alert) ...[
                    const SizedBox(height: 8),
                    for (final label in [
                      if (isolation) 'AISLAMIENTO',
                      if (cleaning) 'Área expuesta: desinfectar al desocupar',
                      if (urgent > 0) 'Por atender: $urgent',
                    ])
                      Text(
                        label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: colors.error,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                  const Divider(height: 24),
                  Text(
                    'Pendientes: ${tasks.length}',
                    style: theme.textTheme.titleSmall,
                  ),
                  if (paused > 0) Text('Pospuestas: $paused'),
                  if (upcoming.isNotEmpty)
                    Text(
                      'Próxima tarea: ${TimeOfDay.fromDateTime(upcoming.first.dueAt.toLocal()).format(context)}',
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
