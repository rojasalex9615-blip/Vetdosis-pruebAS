import 'package:flutter/material.dart';

Duration _duration(BuildContext context, int ms) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : Duration(milliseconds: ms);

/// Keep the indicator separate from the interactive targets and the center ray.
class DockSelection extends StatelessWidget {
  const DockSelection({super.key, required this.bar});
  final NavigationBar bar;
  @override
  Widget build(BuildContext context) {
    final count = bar.destinations.length;
    // Keep the full 48 dp touch targets, even in a five-slot 320 dp dock.
    return LayoutBuilder(
      builder: (context, bounds) {
        final inset = ((bounds.maxWidth - 48 * count) / 2).clamp(0.0, 14.0);
        return Padding(
          padding: EdgeInsets.symmetric(horizontal: inset),
          child: Stack(
            children: [
              bar,
              Positioned(
                left: 0,
                right: 0,
                bottom: 5,
                child: IgnorePointer(
                  child: AnimatedAlign(
                    alignment: AlignmentDirectional(
                      2 * bar.selectedIndex / (count - 1) - 1,
                      0,
                    ),
                    duration: _duration(context, 240),
                    curve: Curves.easeInOutCubic,
                    child: FractionallySizedBox(
                      widthFactor: 1 / count,
                      child: Center(
                        child: Container(
                          width: 28,
                          height: 3,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Animate paint only. Counts and the chart's layout are final from frame one.
class GrowingBar extends StatelessWidget {
  const GrowingBar({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: _duration(context, 420),
    curve: Curves.easeOutCubic,
    child: child,
    builder: (context, t, bar) => Transform.scale(
      scaleY: t,
      alignment: Alignment.bottomCenter,
      child: bar,
    ),
  );
}

class SaveConfirmation extends StatelessWidget {
  const SaveConfirmation(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      children: [
        TweenAnimationBuilder<double>(
          duration: _duration(context, 270),
          tween: Tween(begin: 0, end: 1),
          curve: Curves.easeOutBack,
          builder: (context, t, icon) => Transform.scale(scale: t, child: icon),
          child: const Icon(Icons.check_circle_rounded, size: 22),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
      ],
    ),
  );
}

/// Only the incoming tab is mounted. Prior clinical content cannot linger.
class RecordTabReveal extends StatelessWidget {
  const RecordTabReveal({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 190),
      curve: Curves.easeOutCubic,
      child: child,
      builder: (context, v, content) => Transform.translate(
        offset: Offset(0, 6 * (1 - v)),
        child: Opacity(opacity: .45 + .55 * v, child: content),
      ),
    );
  }
}
