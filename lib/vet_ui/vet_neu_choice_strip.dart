import 'package:flutter/material.dart';

import '../core/widgets/contrast.dart';
import '../core/widgets/neu_identity.dart';
import '../core/widgets/workspace_panel.dart';
import 'vet_theme.dart';

/// Single-row navigation that keeps labels complete even on narrow screens.
/// ChoiceChip retains focus, selected semantics and the existing tap behavior.
class VetNeuChoiceStrip<T> extends StatelessWidget {
  const VetNeuChoiceStrip({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final List<(T, String, IconData, Color)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final neu = theme.extension<WorkspaceStyle>()?.neumorphic == true;
    final surface = theme.colorScheme.surface;
    return Semantics(
      label: 'Opciones desplazables horizontalmente',
      container: true,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Row(
          spacing: 10,
          children: [
            for (final (value, label, icon, accent) in options)
              Builder(builder: (context) {
                final active = value == selected;
                final bg = Color.alphaBlend(
                  accent.withValues(alpha: active ? .25 : .07),
                  surface,
                );
                final ink = readableOn(accent, bg);
                final shape = BorderRadius.circular(20);
                final chip = ChoiceChip(
                  avatar: DecoratedBox(
                    decoration: BoxDecoration(
                      color: active ? ink : Colors.transparent,
                      border: Border.all(color: ink),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        icon,
                        size: 18,
                        color: active ? readableOn(surface, ink) : ink,
                      ),
                    ),
                  ),
                  label: Text(label),
                  labelStyle: TextStyle(
                    color: readableOn(theme.colorScheme.onSurface, bg, objetivo: 4.5),
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                  showCheckmark: false,
                  selected: active,
                  selectedColor: bg,
                  backgroundColor: bg,
                  side: BorderSide(color: accent.withValues(alpha: active ? .55 : .24)),
                  shape: RoundedRectangleBorder(borderRadius: shape),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  onSelected: (chosen) {
                    if (chosen) onChanged(value);
                  },
                );
                if (!neu) return chip;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: shape,
                    boxShadow: active ? null : neuShadows(dark, depth: .55),
                  ),
                  child: neuPressLayer(
                    context,
                    active ? {WidgetState.pressed} : {},
                    20,
                    chip,
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
