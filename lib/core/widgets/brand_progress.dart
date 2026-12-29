import 'package:flutter/material.dart';
import '../../vet_ui/vet_icons.dart';

/// A known fraction fills vertically. Waiting for a server only pulses.
class PawProgress extends StatefulWidget {
  const PawProgress({
    super.key,
    this.value,
    this.size = 40,
    this.label = 'Cargando',
  }) : assert(value == null || value >= 0 && value <= 1);
  final double? value;
  final double size;
  final String label;
  @override
  State<PawProgress> createState() => _PawProgressState();
}

class _PawProgressState extends State<PawProgress>
    with SingleTickerProviderStateMixin {
  late final pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool reduced = false;
  void sync() {
    if (widget.value == null && !reduced) {
      if (!pulse.isAnimating) pulse.repeat(reverse: true);
    } else {
      pulse.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    sync();
  }

  @override
  void didUpdateWidget(PawProgress old) {
    super.didUpdateWidget(old);
    sync();
  }

  @override
  void dispose() {
    pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final value = widget.value;
    final size = widget.size;
    final ink = dark ? const Color(0xff62ebdf) : const Color(0xff007d85);
    final paw = ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (r) => LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: [ink, dark ? const Color(0xffb39aff) : const Color(0xff7452cb)],
      ).createShader(r),
      child: Icon(VetIcons.paw, size: size, color: Colors.white),
    );
    return Semantics(
      label: widget.label,
      value: value == null ? null : '${(value * 100).round()}%',
      child: Center(
        heightFactor: 1,
        child: AnimatedBuilder(
          animation: pulse,
          builder: (context, _) {
            final strength = value != null || reduced
                ? 1.0
                : .42 + .58 * Curves.easeInOut.transform(pulse.value);
            return Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  VetIcons.paw,
                  size: size,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: .14),
                  shadows: [
                    if (value != 0)
                      Shadow(
                        color: ink.withValues(alpha: .34 * strength),
                        blurRadius: size * .32,
                      ),
                  ],
                ),
                if (value == null)
                  Opacity(opacity: strength, child: paw)
                else
                  Positioned.fill(
                    child: ClipRect(clipper: _Fill(value), child: paw),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Fill extends CustomClipper<Rect> {
  const _Fill(this.fraction);
  final double fraction;
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, size.height * (1 - fraction), size.width, size.height);
  @override
  bool shouldReclip(_Fill old) => fraction != old.fraction;
}

/// With known progress the trail stays lit. For an open-ended wait only
/// the last few footsteps are visible, so a loop never implies completion.
class BrandProgressBar extends StatefulWidget {
  const BrandProgressBar({super.key, this.value, this.compact = false})
    : assert(value == null || value >= 0 && value <= 1);
  final double? value;
  final bool compact;
  @override
  State<BrandProgressBar> createState() => _TrailState();
}

class _TrailState extends State<BrandProgressBar>
    with SingleTickerProviderStateMixin {
  late final walk = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2100),
  );
  bool reduced = false;
  void sync() {
    if (widget.value == null && !reduced) {
      if (!walk.isAnimating) walk.repeat();
    } else {
      walk.stop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduced = MediaQuery.disableAnimationsOf(context);
    sync();
  }

  @override
  void didUpdateWidget(BrandProgressBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    sync();
  }

  @override
  void dispose() {
    walk.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final colors = dark
        ? const [Color(0xff68ead8), Color(0xff6dcaff), Color(0xffc1a3ff)]
        : const [Color(0xff008483), Color(0xff397adb), Color(0xff8153ce)];
    final value = widget.value;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Semantics(
      label: 'Cargando',
      value: value == null ? null : '${(value * 100).round()}%',
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = bounds.hasBoundedWidth ? bounds.maxWidth : 160.0;
          final count = (width / 23).floor().clamp(1, 16);
          final size = (width / count - 3).clamp(
            0.0,
            widget.compact ? 14.0 : 17.0,
          );
          final muted = scheme.onSurface.withValues(alpha: dark ? .19 : .14);
          return RepaintBoundary(
            child: SizedBox(
              width: width,
              height: 26,
              child: AnimatedBuilder(
                animation: walk,
                builder: (context, _) {
                  final head = walk.value * count;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (int i = 0; i < count; i++)
                        Builder(
                          builder: (context) {
                            final x = count == 1 ? 0.0 : i / (count - 1);
                            final ink = Color.lerp(
                              colors[x < .5 ? 0 : 1],
                              colors[x < .5 ? 1 : 2],
                              x < .5 ? x * 2 : x * 2 - 1,
                            )!;
                            final age = (head - i) % count;
                            final strength = value != null
                                ? (value * count - i).clamp(0.0, 1.0)
                                : reduced
                                ? .68
                                : (1 - age / 4).clamp(0.0, 1.0);
                            final leading =
                                value == null && !reduced && age < 1;
                            return Transform.translate(
                              offset: Offset(0, i.isEven ? -3 : 3),
                              child: Transform.rotate(
                                angle:
                                    (rtl ? -1 : 1) * (i.isEven ? 1.38 : 1.76),
                                child: Icon(
                                  VetIcons.paw,
                                  size: size,
                                  color: Color.lerp(muted, ink, strength),
                                  shadows: leading
                                      ? [
                                          Shadow(
                                            color: ink.withValues(alpha: .48),
                                            blurRadius: 7,
                                          ),
                                        ]
                                      : null,
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }
}
