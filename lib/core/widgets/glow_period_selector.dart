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
        text.dispose();
        return Align(
          alignment: Alignment.centerRight,
          child: Tooltip(
            message: 'Periodo: $label',
            child: Semantics(
              label: 'Periodo de consulta',
              child: AccentGlow(
                color: VetColors.violet,
                radius: 18,
                emphasis: .65,
                child: SizedBox(
                  width: width,
                  child: GlassSurface(
                    padding: EdgeInsets.zero,
                    radius: 18,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: VetColors.violet.withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<ViewPeriod>(
                            value: value,
                            isExpanded: true,
                            isDense: false,
                            style: style,
                            icon: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: purple,
                              size: 18,
                            ),
                            items: [
                              if (allowAll)
                                const DropdownMenuItem<ViewPeriod>(
                                  value: null,
                                  child: Text(
                                    'Todas las consultadas',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              for (final period in ViewPeriod.values)
                                DropdownMenuItem(
                                  value: period,
                                  child: Text(
                                    period.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: onChanged,
                          ),
                        ),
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
