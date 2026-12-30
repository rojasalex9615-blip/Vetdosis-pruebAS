import 'package:flutter/material.dart';

import '../core/widgets/contrast.dart';
import '../core/widgets/accent_glow.dart';
import '../core/widgets/neu_identity.dart';
import '../core/widgets/workspace_panel.dart';

/// Single-row navigation that keeps labels complete even on narrow screens.
/// ChoiceChip retains focus, selected semantics and the existing tap behavior.
class VetNeuChoiceStrip<T> extends StatelessWidget {
  const VetNeuChoiceStrip({
    super.key,
    this.controller,
    this.revealSelection = false,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final ScrollController? controller;
  final bool revealSelection;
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
        controller: controller,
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
                final shape = BorderRadius.circular(28);
                final chip = ChoiceChip(
                  avatar: Icon(icon, size: 20, color: ink),
                  label: Text(label),
                  labelStyle: TextStyle(
                    color: readableOn(theme.colorScheme.onSurface, bg, objetivo: 4.5),
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  ),
                  elevation: active ? 0 : 1,
                  pressElevation: 0,
                  showCheckmark: false,
                  selected: active,
                  selectedColor: bg,
                  backgroundColor: bg,
                  side: WidgetStateBorderSide.resolveWith((states) => BorderSide(
                    color: states.contains(WidgetState.focused) ? ink : accent.withValues(alpha: active ? .55 : .24),
                    width: states.contains(WidgetState.focused) ? 1.5 : 1,
                  )),
                  shape: RoundedRectangleBorder(borderRadius: shape),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  onSelected: (chosen) {
                    if (!chosen) return;
                    if (revealSelection) {
                      // Slide the chip into view without scrolling the form.
                      Scrollable.of(context, axis: Axis.horizontal).position.ensureVisible(
                        context.findRenderObject()!,
                        alignment: .5,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        curve: Curves.easeOut,
                      );
                    }
                    onChanged(value);
                  },
                );
                if (!neu) return chip;
                return AccentGlow(
                  color: accent, radius: 28, emphasis: active ? .65 : .24,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: shape,
                      boxShadow: active ? null : neuShadows(dark, depth: .55),
                    ),
                    child: chip,
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
