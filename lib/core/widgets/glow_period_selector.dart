import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../vet_ui/vet_theme.dart';
import 'accent_glow.dart';
import 'glass_surface.dart';
import 'contrast.dart';

enum ViewPeriod {
  today('Hoy'),
  week('Semana'),
  month('Mes'),
  sixMonths('Últimos 6 meses');

  const ViewPeriod(this.label);
  final String label;
  ({DateTime start, DateTime end}) window(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (this) {
      ViewPeriod.today => (
        start: today,
        end: DateTime(today.year, today.month, today.day + 1),
      ),
      ViewPeriod.week => (
        start: DateTime(today.year, today.month, today.day - today.weekday + 1),
        end: DateTime(today.year, today.month, today.day - today.weekday + 8),
      ),
      ViewPeriod.month => (
        start: DateTime(today.year, today.month),
        end: DateTime(today.year, today.month + 1),
      ),
      ViewPeriod.sixMonths => (
        start: DateTime(today.year, today.month - 5),
        end: DateTime(today.year, today.month, today.day + 1),
      ),
    };
  }

  bool includes(DateTime date, DateTime now) {
    final range = window(now);
    return !date.isBefore(range.start) && date.isBefore(range.end);
  }
}

/// Compact trailing glass pill: its width follows the selected label and text scale.
class GlowPeriodSelector extends StatelessWidget {
  const GlowPeriodSelector({
    super.key,
    required this.value,
    required this.onChanged,
    this.allowAll = false,
  });
  final ViewPeriod? value;
  final ValueChanged<ViewPeriod?> onChanged;
  final bool allowAll;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final purple = readableOn(
      VetColors.violet,
      theme.colorScheme.surface,
      objetivo: 4.5,
    );
    final style = theme.textTheme.labelSmall?.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: purple,
    );
    final label = value?.label ?? 'Todas las consultadas';
    return LayoutBuilder(
      builder: (context, constraints) {
        final text = TextPainter(
          text: TextSpan(text: label, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        final available = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width - 48;
        final width = math.min(
          math.max(text.width + 46, 88.0),
          math.min(260.0, available),
        );
        final textHeight = text.height;
        text.dispose();
        return Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: width,
            height: math.max(48, textHeight + 12),
            child: PopupMenuButton<int>(
              tooltip: 'Periodo: $label',
              padding: EdgeInsets.zero,
              initialValue: value?.index ?? -1,
              onSelected: (index) =>
                  onChanged(index == -1 ? null : ViewPeriod.values[index]),
              itemBuilder: (_) => [
                if (allowAll)
                  const PopupMenuItem(
                    value: -1,
                    child: Text('Todas las consultadas'),
                  ),
                for (final period in ViewPeriod.values)
                  PopupMenuItem(value: period.index, child: Text(period.label)),
              ],
              child: Center(
                child: AccentGlow(
                  color: VetColors.violet,
                  radius: 16,
                  emphasis: .65,
                  child: GlassSurface(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    radius: 16,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: VetColors.violet.withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Expanded(
                            child: Text(
                              label,
                              style: style,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: purple,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
