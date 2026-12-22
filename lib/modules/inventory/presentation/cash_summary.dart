import 'package:flutter/material.dart';
import '../../../core/widgets/accent_glow.dart';
import '../../../core/widgets/glass_surface.dart';

class CashSummary extends StatelessWidget {
  const CashSummary({
    super.key,
    required this.title,
    required this.icon,
    required this.details,
    this.warning = false,
  });
  final String title;
  final IconData icon;
  final List<String> details;
  final bool warning;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = warning
        ? (theme.brightness == Brightness.dark
              ? const Color(0xffffcf84)
              : const Color(0xff854800))
        : theme.colorScheme.primary;
    return GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              AccentGlow(
                color: accent,
                child: CircleAvatar(
                  radius: 19,
                  backgroundColor: accent.withValues(alpha: .1),
                  child: Icon(icon, color: accent, size: 21),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 20),
          for (final detail in details)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(detail, style: theme.textTheme.bodyMedium),
            ),
        ],
      ),
    );
  }
}
