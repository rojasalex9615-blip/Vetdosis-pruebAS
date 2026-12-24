import 'package:flutter/material.dart';
import '../../../core/widgets/accent_glow.dart';

class DoseMetric extends StatelessWidget {
  const DoseMetric({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.highlight = false,
  });
  final String label, value;
  final IconData icon;
  final bool highlight;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = highlight ? colors.primary : colors.onSurfaceVariant;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .075),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AccentGlow(
                color: ink,
                enabled: highlight,
                child: Icon(icon, size: 18, color: ink),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: theme.textTheme.labelLarge)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style:
                (highlight
                        ? theme.textTheme.headlineSmall
                        : theme.textTheme.titleMedium)
                    ?.copyWith(fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}
