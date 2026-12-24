import 'package:flutter/material.dart';
import '../../../core/widgets/accent_glow.dart';
import '../../../vet_ui/vet_icons.dart';

class MedicationIcon extends StatelessWidget {
  const MedicationIcon({super.key, this.commercial = false});
  final bool commercial;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = commercial ? colors.tertiary : colors.primary;
    return AccentGlow(
      color: accent,
      emphasis: .45,
      child: CircleAvatar(
        radius: 19,
        backgroundColor: accent.withValues(alpha: .1),
        child: Icon(
          commercial ? VetIcons.medicineBottle : VetIcons.pills,
          color: accent,
          size: 21,
        ),
      ),
    );
  }
}

class PublishedDosePanel extends StatelessWidget {
  const PublishedDosePanel({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.symmetric(vertical: 6),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primary.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );
}
