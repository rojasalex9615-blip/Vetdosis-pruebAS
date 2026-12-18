import 'package:flutter/material.dart';

/// Shared decorative halo, enabled by the neumorphic application theme.
class AccentGlowStyle extends ThemeExtension<AccentGlowStyle> {
  const AccentGlowStyle({this.enabled = false});
  final bool enabled;
  @override
  AccentGlowStyle copyWith({bool? enabled}) =>
      AccentGlowStyle(enabled: enabled ?? this.enabled);
  @override
  AccentGlowStyle lerp(covariant AccentGlowStyle? other, double t) =>
      t < .5 ? this : other ?? this;
}

/// Tono vivo del acento para el icono y el halo de una forma translúcida.
///
/// El relleno de la forma sigue siendo el acento al 15 %; el icono y el halo
/// usan este tono, más saturado y algo más claro, para que el resalte se
/// distinga del fondo sin cambiar la paleta de la sección.
Color vividAccent(Color color) {
  final hsl = HSLColor.fromColor(color);
  return hsl
      .withSaturation((hsl.saturation + .18).clamp(.65, 1.0))
      .withLightness((hsl.lightness + .07).clamp(.38, .70))
      .toColor();
}

/// Opacity of the broad colored halo, before local emphasis is applied.
///
/// Graphite needs a visible light source; on pale surfaces the same light
/// would read as a heavy colored shadow. Keep the two strengths intentional.
double accentGlowOpacity(Brightness brightness) =>
    brightness == Brightness.dark ? .48 : .14;

/// Blur sigma of the broad halo, in logical pixels.
double accentGlowBlur(Brightness brightness) =>
    brightness == Brightness.dark ? 11 : 6;

/// Paint-only halo: does not alter layout, hit targets, text, or semantic states.
class AccentGlow extends StatelessWidget {
  const AccentGlow({
    super.key,
    required this.color,
    required this.child,
    this.radius = 32,
    this.enabled = true,
    this.emphasis = .75,
  });
  final Color color;
  final Widget child;
  final double radius, emphasis;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!enabled || theme.extension<AccentGlowStyle>()?.enabled != true) {
      // Keep the child subtree stable if the preview option changes.
      return CustomPaint(child: child);
    }
    final hsl = HSLColor.fromColor(color);
    final luminous = hsl
        .withSaturation(hsl.saturation.clamp(.70, .92))
        .withLightness(.56)
        .toColor();
    return CustomPaint(
      painter: _AccentHalo(
        luminous,
        radius,
        emphasis.clamp(0.0, 1.0).toDouble(),
        accentGlowOpacity(theme.brightness),
        accentGlowBlur(theme.brightness),
      ),
      child: child,
    );
  }
}

class _AccentHalo extends CustomPainter {
  const _AccentHalo(
    this.color,
    this.radius,
    this.emphasis,
    this.opacity,
    this.blur,
  );
  final Color color;
  final double radius, emphasis, opacity, blur;
  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.drawRRect(
      shape.inflate(1),
      Paint()
        ..color = color.withValues(alpha: opacity * emphasis)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..color = color.withValues(alpha: opacity * emphasis * .55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur * .4),
    );
  }

  @override
  bool shouldRepaint(covariant _AccentHalo old) =>
      old.color != color ||
      old.radius != radius ||
      old.emphasis != emphasis ||
      old.opacity != opacity ||
      old.blur != blur;
}

/// Shared accent icon; neutral/unselected icons keep their original widget.
class AccentIcon extends StatelessWidget {
  const AccentIcon(
    this.icon, {
    super.key,
    this.color,
    this.size,
    this.emphasis = 1,
    this.enabled = true,
  });
  final IconData icon;
  final Color? color;
  final double? size;
  final double emphasis;
  final bool enabled;
  @override
  Widget build(BuildContext context) => AccentGlow(
    color: color ?? Theme.of(context).colorScheme.primary,
    radius: 12,
    emphasis: emphasis,
    enabled: enabled,
    child: Icon(icon, color: color, size: size),
  );
}

/// Retains the chip's key, callbacks and selected/disabled state.
Widget glowChip(Widget chip) =>
    _AccentChip(key: chip.key == null ? null : ValueKey(chip.key), child: chip);

class _AccentChip extends StatelessWidget {
  const _AccentChip({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final selected = switch (child) {
      ChoiceChip chip => chip.selected && chip.onSelected != null,
      FilterChip chip => chip.selected && chip.onSelected != null,
      _ => false,
    };
    return AccentGlow(
      color: Theme.of(context).colorScheme.primary,
      enabled: selected,
      emphasis: .85,
      radius: 16,
      child: child,
    );
  }
}

/// Forma redondeada que ademas pinta un halo del color [glow] por fuera.
///
/// Sirve donde el tema solo deja pasar una forma y un color —el indicador de
/// la barra inferior, por ejemplo— y no hay hueco para una sombra. El halo se
/// pinta solo fuera de la forma, asi que el relleno translucido de dentro no
/// se ensucia.
class GlowRoundedBorder extends RoundedRectangleBorder {
  const GlowRoundedBorder({
    required this.glow,
    this.blur = 6,
    super.side,
    super.borderRadius,
  });

  final Color glow;
  final double blur;

  @override
  GlowRoundedBorder copyWith({
    BorderSide? side,
    BorderRadiusGeometry? borderRadius,
  }) => GlowRoundedBorder(
    glow: glow,
    blur: blur,
    side: side ?? this.side,
    borderRadius: borderRadius ?? this.borderRadius,
  );

  @override
  ShapeBorder scale(double t) => GlowRoundedBorder(
    glow: glow.withValues(alpha: glow.a * t),
    blur: blur,
    side: side.scale(t),
    borderRadius: borderRadius * t,
  );

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    final shape = borderRadius.resolve(textDirection).toRRect(rect);
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect.inflate(blur * 3))
        ..addRRect(shape),
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..color = glow
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
    );
    canvas.restore();
    super.paint(canvas, rect, textDirection: textDirection);
  }

  @override
  bool operator ==(Object other) =>
      other is GlowRoundedBorder &&
      other.glow == glow &&
      other.blur == blur &&
      other.side == side &&
      other.borderRadius == borderRadius;

  @override
  int get hashCode => Object.hash(glow, blur, side, borderRadius);
}
