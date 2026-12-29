import '../../../vet_ui/vet_components.dart' show VetIconBox;
import '../../../core/widgets/workspace_panel.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/accent_glow.dart';
import '../../../core/widgets/glass_surface.dart';

class CashSummary extends StatelessWidget {
  const CashSummary({
    super.key,
    required this.title,
    this.amount,
    required this.icon,
    required this.details,
    this.warning = false,
  });
  final String title;
  final String? amount;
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
              if (theme.extension<WorkspaceStyle>()?.neumorphic == true &&
                  !MediaQuery.highContrastOf(context))
                VetIconBox(
                  icon: icon,
                  accent: accent,
                  size: 44,
                  softGlyphGlow: true,
                )
              else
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: amount == null
                          ? theme.textTheme.titleMedium
                          : theme.textTheme.labelLarge,
                    ),
                    if (amount != null)
                      Text(
                        amount!,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (details.isNotEmpty) const Divider(height: 20),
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

/// Keeps the amount together and moves it below its label on narrow screens.
class CashAmount extends StatelessWidget {
  const CashAmount(this.label, this.amount, {super.key, this.emphasis = false});
  final String label, amount;
  final bool emphasis;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Semantics(
        container: true,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 2,
          children: [
            Text(label, style: theme.textTheme.bodyMedium),
            Text(
              amount,
              style:
                  (emphasis
                          ? theme.textTheme.titleLarge
                          : theme.textTheme.titleSmall)
                      ?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: emphasis ? theme.colorScheme.primary : null,
                      ),
            ),
          ],
        ),
      ),
    );
  }
}
