import '../core/widgets/workspace_panel.dart';
import 'package:flutter/material.dart';
import '../core/widgets/accent_glow.dart';
import 'vet_components.dart';

class ClinicalPanel extends StatelessWidget {
  const ClinicalPanel(
    this.title,
    this.icon, {
    super.key,
    this.children = const [],
    this.warning = false,
    this.accent,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;
  final bool warning;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = warning
        ? theme.colorScheme.error
        : accent ?? theme.colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: VetCard(
        accent: accent == null ? null : tone,
        glassPanel: accent != null,
        radius: 20,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (accent != null)
                  VetIconBox(
                    icon: icon,
                    accent: tone,
                    size: 42,
                    softGlyphGlow: true,
                  )
                else
                  AccentGlow(
                    color: tone,
                    radius: 12,
                    emphasis: .45,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: tone.withValues(alpha: .11),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, size: 20, color: tone),
                    ),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: warning ? tone : null,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (children.isNotEmpty) const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Keeps the usual Material card in classic and high-contrast modes.
class ClinicalRecordCard extends StatelessWidget {
  const ClinicalRecordCard({
    super.key,
    required this.child,
    this.accent,
    this.highlighted = false,
  });

  final Widget child;
  final Color? accent;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (theme.extension<WorkspaceStyle>()?.neumorphic != true ||
        MediaQuery.highContrastOf(context)) {
      return Card(
        color: highlighted ? theme.colorScheme.secondaryContainer : null,
        child: child,
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: VetCard(
        padding: EdgeInsets.zero,
        radius: 20,
        accent: accent,
        glassPanel: highlighted,
        frosted: accent == null,
        child: child,
      ),
    );
  }
}
