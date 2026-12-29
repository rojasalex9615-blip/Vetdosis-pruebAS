import 'package:flutter/material.dart';
import 'workspace_panel.dart';

/// Flutter still paints the animated check, dash, focus, and error outline.
class NeuCheckShape extends RoundedRectangleBorder {
  const NeuCheckShape(this.primary, this.dark)
    : super(borderRadius: const BorderRadius.all(Radius.circular(5)));

  final Color primary;
  final bool dark;

  @override
  void paintInterior(
    Canvas canvas,
    Rect rect,
    Paint paint, {
    TextDirection? textDirection,
  }) {
    final box = borderRadius.resolve(textDirection).toRRect(rect);
    if (paint.color.toARGB32() == primary.toARGB32()) {
      canvas.drawRRect(
        box,
        Paint()
          ..color = primary.withValues(alpha: dark ? .38 : .23)
          ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 3),
      );
      canvas.drawRRect(
        box,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              primary,
              Color.lerp(
                primary,
                dark ? const Color(0xffc6baff) : const Color(0xff5447ad),
                .76,
              )!,
            ],
          ).createShader(rect),
      );
    } else if (paint.color.a == 0) {
      canvas.drawRRect(
        box,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              dark ? Colors.black54 : const Color(0x44435078),
              Colors.transparent,
              Colors.white24,
            ],
            stops: const [0, .42, 1],
          ).createShader(rect),
      );
    } else {
      super.paintInterior(canvas, rect, paint, textDirection: textDirection);
    }
  }
}

/// Keep the native switch for dragging, keyboard focus and accessibility.
class NeuSwitchTile extends StatelessWidget {
  const NeuSwitchTile({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
  });
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final Widget? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (theme.extension<WorkspaceStyle>()?.neumorphic != true ||
        MediaQuery.highContrastOf(context) ||
        onChanged == null) {
      return SwitchListTile(
        value: value,
        onChanged: onChanged,
        title: title,
        subtitle: subtitle,
      );
    }
    final dark = theme.brightness == Brightness.dark;
    final colors = theme.colorScheme;
    final accent = colors.primary;
    final end = dark ? const Color(0xffb4aaff) : const Color(0xff554cae);
    const lens = AssetImage('assets/app/pearl_lens.png');
    return MergeSemantics(
      child: ListTile(
        title: title,
        subtitle: subtitle,
        onTap: () => onChanged!(!value),
        trailing: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              width: 52,
              height: 32,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 190),
              curve: Curves.easeOutCubic,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: value ? accent : colors.outline),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: value
                      ? [accent, Color.lerp(accent, end, .85)!]
                      : [
                          Color.alphaBlend(Colors.black26, colors.surface),
                          colors.surface,
                        ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(
                      alpha: value ? (dark ? .33 : .2) : 0,
                    ),
                    blurRadius: 9,
                  ),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
              activeThumbImage: lens,
              inactiveThumbImage: lens,
              trackColor: const WidgetStatePropertyAll(Colors.transparent),
              trackOutlineColor: const WidgetStatePropertyAll(
                Colors.transparent,
              ),
              thumbColor: const WidgetStatePropertyAll(Color(0xffeff2ff)),
              thumbIcon: WidgetStateProperty.resolveWith(
                (s) => Icon(
                  s.contains(WidgetState.selected)
                      ? Icons.check_rounded
                      : Icons.remove_rounded,
                  color: const Color(0xff344062),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A recessed rim and a small reflection over the native animated radio.
class NeuRadioTile<T> extends StatelessWidget {
  const NeuRadioTile({
    super.key,
    required this.value,
    required this.title,
    this.subtitle,
  });
  final T value;
  final Widget title;
  final Widget? subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final group = RadioGroup.maybeOf<T>(context);
    if (theme.extension<WorkspaceStyle>()?.neumorphic != true ||
        MediaQuery.highContrastOf(context) ||
        group == null) {
      return RadioListTile<T>(value: value, title: title, subtitle: subtitle);
    }
    final selected = group.groupValue == value;
    final dark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 160);
    return MergeSemantics(
      child: ListTile(
        title: title,
        subtitle: subtitle,
        onTap: () {
          if (!selected) group.onChanged(value);
        },
        leading: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              duration: duration,
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    dark ? Colors.black87 : const Color(0xff969db5),
                    theme.colorScheme.surface,
                    dark ? Colors.white24 : Colors.white,
                  ],
                ),
                boxShadow: [
                  BoxShadow(
                    color: primary.withValues(
                      alpha: selected ? (dark ? .4 : .23) : 0,
                    ),
                    blurRadius: 10,
                  ),
                ],
              ),
            ),
            Radio<T>(
              value: value,
              backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
            ),
            IgnorePointer(
              child: AnimatedOpacity(
                opacity: selected ? 1 : 0,
                duration: duration,
                child: Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      center: Alignment(-.4, -.5),
                      radius: .85,
                      colors: [
                        Colors.white70,
                        Colors.transparent,
                        Colors.black26,
                      ],
                      stops: [0, .42, 1],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Edge lighting follows the actual bounds of a Material control.
class NeuRim extends RoundedRectangleBorder {
  const NeuRim(
    this.dark, {
    required super.borderRadius,
    super.side,
    this.inset = false,
  });
  final bool dark;
  final bool inset;

  @override
  NeuRim copyWith({BorderSide? side, BorderRadiusGeometry? borderRadius}) =>
      NeuRim(
        dark,
        borderRadius: borderRadius ?? this.borderRadius,
        side: side ?? this.side,
        inset: inset,
      );

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    super.paint(canvas, rect, textDirection: textDirection);
    if (rect.shortestSide < 8) return;
    final box = borderRadius.resolve(textDirection).toRRect(rect);
    final light = dark ? Colors.white24 : Colors.white70;
    final shade = dark ? Colors.black54 : const Color(0x55485477);
    final edge = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: inset ? [shade, light] : [light, shade],
    ).createShader(rect);
    canvas.save();
    canvas.clipRRect(box);
    canvas.drawRRect(
      box,
      Paint()
        ..shader = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawRRect(
      box.deflate(.8),
      Paint()
        ..shader = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );
    canvas.restore();
  }

  @override
  bool operator ==(Object other) =>
      other is NeuRim &&
      super == other &&
      dark == other.dark &&
      inset == other.inset;
  @override
  int get hashCode => Object.hash(super.hashCode, dark, inset);
}
