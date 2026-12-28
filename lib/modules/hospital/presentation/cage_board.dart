import '../../../core/widgets/workspace_panel.dart';
import '../../../vet_ui/vet_theme.dart';
import 'dart:math' as math;
import '../../../core/widgets/glass_surface.dart';
import '../../../vet_ui/vet_components.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/species_icons.dart';
import '../../../vet_ui/vet_icons.dart';
import '../domain/hospital_models.dart';

IconData staySpeciesIcon(HospitalStay stay) =>
    indicatedSpeciesIcons([stay.species]).firstOrNull?.$2 ?? VetIcons.paw;

/// One tile per visible stay. A missing stay is not evidence of an empty cage.
class CageBoard extends StatelessWidget {
  const CageBoard({
    super.key,
    required this.stays,
    required this.snapshot,
    required this.pending,
    required this.now,
    required this.onOpen,
    this.indicators,
  });
  final List<HospitalStay> stays;
  final HospitalSnapshot snapshot;
  final Map<String, List<HospitalTask>> pending;
  final DateTime now;
  final ValueChanged<HospitalStay> onOpen;
  final Widget Function(HospitalStay)? indicators;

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
            GlassSurface(
              child: Row(
                children: [
                  const VetIconBox(
                    icon: Icons.grid_view_rounded,
                    accent: VetColors.lilac,
                    size: 38,
                    softGlyphGlow: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Estancias activas · ${stays.length}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          'Pendientes de la fecha seleccionada · hora local',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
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
    final accent = alert
        ? colors.error
        : tasks.isEmpty
        ? colors.tertiary
        : colors.primary;
    final neu = theme.extension<WorkspaceStyle>()?.neumorphic == true &&
        !MediaQuery.highContrastOf(context);
    final dark = theme.brightness == Brightness.dark;
    final softAlert = neu && dark;
    final taskSurface = colors.surface.withValues(alpha: dark ? .78 : .62);
    // Keep the task summary quieter than the clinical alert above it.
    final taskTint = alert ? .025 : (dark ? .065 : .045);
    final warningInk = softAlert ? colors.error : colors.onErrorContainer;
    final name = stay.cage.trim().isEmpty
        ? 'Sin asignar'
        : 'Jaula ${stay.cageLabel}';
    Widget line(IconData icon, String text, {bool warning = false, String? label}) {
      final ink = warning ? warningInk : colors.onSurface;
      return Row(
        children: [
          Icon(icon, size: 18, color: warning ? ink : colors.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              label == null ? TextSpan(text: text) : vetLabelSpan(label, text),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: ink,
                fontWeight: warning ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ),
        ],
      );
    }

    return VetCard(
      padding: EdgeInsets.zero,
      child: InkWell(
        key: ValueKey('stay-${stay.id}'),
        onTap: () => onOpen(stay),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: accent.withValues(alpha: .48)),
            gradient: neu
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      accent.withValues(alpha: dark ? .16 : .10),
                      colors.surface.withValues(alpha: .20),
                      accent.withValues(alpha: .045),
                    ],
                  )
                : null,
            color: !neu && alert ? colors.errorContainer.withValues(alpha: .12) : null,
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  VetIconBox(
                    icon: staySpeciesIcon(stay),
                    accent: accent,
                    size: 42,
                    softGlyphGlow: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            color: accent.withValues(alpha: .12),
                          ),
                          child: Text(name, style: theme.textTheme.labelLarge),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          stay.patientName,
                          style: theme.textTheme.titleLarge,
                        ),
                        Text(stay.species, style: theme.textTheme.bodyMedium),
                      ],
                    ),
                  ),
                  VetBareIcon(icon: Icons.chevron_right_rounded, accent: accent, size: 24, glow: true),
                ],
              ),
              if (alert) ...[
                const SizedBox(height: 12),
                TweenAnimationBuilder<double>(
                  key: ValueKey((stay.id, isolation, cleaning, urgent)),
                  tween: Tween(begin: 0, end: 1),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 1700),
                  builder: (context, t, child) {
                    final pulse = math
                        .pow(math.sin(2 * math.pi * t), 2)
                        .toDouble();
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: softAlert
                            ? Color.alphaBlend(colors.error.withValues(alpha: .12), colors.surface)
                            : colors.errorContainer,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: colors.error.withValues(
                            alpha: .24 + .45 * pulse,
                          ),
                        ),
                        boxShadow: [
                          if (pulse > .01)
                            BoxShadow(
                              color: colors.error.withValues(
                                alpha: .24 * pulse,
                              ),
                              blurRadius: 12,
                            ),
                        ],
                      ),
                      child: child,
                    );
                  },
                  child: Column(
                    spacing: 6,
                    children: [
                      if (isolation)
                        line(
                          Icons.shield_outlined,
                          'AISLAMIENTO',
                          warning: true,
                        ),
                      if (cleaning)
                        line(
                          Icons.cleaning_services_outlined,
                          'Área expuesta: desinfectar al desocupar',
                          warning: true,
                        ),
                      if (urgent > 0)
                        line(
                          Icons.alarm_rounded,
                          '$urgent',
                          label: 'Por atender', warning: true,
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Container(
                decoration: BoxDecoration(
                  color: neu
                      ? Color.alphaBlend(accent.withValues(alpha: taskTint), taskSurface)
                      : taskSurface,
                  border: Border.all(color: colors.onSurface.withValues(alpha: .10)),
                  borderRadius: BorderRadius.circular(16),
                ),
                padding: const EdgeInsets.all(12),
                child: Column(
                  spacing: 6,
                  children: [
                    line(
                      Icons.checklist_rounded,
                      '${tasks.length}', label: 'Pendientes',
                    ),
                    if (paused > 0)
                      line(Icons.snooze_rounded, '$paused', label: 'Pospuestas'),
                    if (upcoming.isNotEmpty)
                      line(
                        Icons.schedule_rounded,
                        TimeOfDay.fromDateTime(upcoming.first.dueAt.toLocal()).format(context), label: 'Próxima tarea',
                      ),
                  ],
                ),
              ),
              if (indicators != null) indicators!(stay),
            ],
          ),
        ),
      ),
    );
  }
}
