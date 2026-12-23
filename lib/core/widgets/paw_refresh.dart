import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'brand_progress.dart';

/// The shell owns the scroll view; the mounted dashboard owns its data.
class PawRefresh extends StatefulWidget {
  const PawRefresh({super.key, required this.child});
  final Widget child;
  @override
  PawRefreshState createState() => PawRefreshState();
}

class PawRefreshState extends State<PawRefresh> {
  RefreshCallback? reload;
  RefreshIndicatorStatus? status;
  @override
  Widget build(BuildContext context) {
    final waiting =
        status == RefreshIndicatorStatus.refresh ||
        status == RefreshIndicatorStatus.snap;
    final armed = status == RefreshIndicatorStatus.armed;
    final visible = waiting || armed || status == RefreshIndicatorStatus.drag;
    return Stack(
      children: [
        RefreshIndicator.noSpinner(
          onRefresh: () async {
            await reload?.call();
          },
          onStatusChange: (next) {
            if (!mounted) return;
            if (next == RefreshIndicatorStatus.armed && status != next) {
              HapticFeedback.selectionClick();
            }
            setState(() => status = next);
          },
          child: widget.child,
        ),
        if (visible)
          Positioned(
            top: 12,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  shape: const StadiumBorder(),
                  elevation: 4,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PawProgress(
                          size: 26,
                          value: waiting
                              ? null
                              : armed
                              ? 1
                              : .4,
                          label: 'Actualizar resumen',
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            waiting
                                ? 'Actualizando…'
                                : armed
                                ? 'Suelta para actualizar'
                                : 'Desliza para actualizar',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
