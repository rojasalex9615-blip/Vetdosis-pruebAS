import 'package:flutter/material.dart';

import 'action_pastels.dart';
import 'neu_identity.dart';
import 'workspace_panel.dart';

/// Depth 1 is reserved for prominent actions, with no lift when disabled.
class NeuDepthAction extends StatefulWidget {
  const NeuDepthAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.secondary = false,
    this.tint = ActionPastel.sky,
  });
  final Widget icon, label;
  final VoidCallback? onPressed;
  final bool secondary;
  final ActionPastel tint;
  @override
  State<NeuDepthAction> createState() => _NeuDepthActionState();
}

class _NeuDepthActionState extends State<NeuDepthAction> {
  final states = WidgetStatesController();
  final pressed = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    // ButtonStyleButton updates disabled/pressed during its own build.
    states.addListener(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) pressed.value = states.value.contains(WidgetState.pressed);
      });
    });
  }

  @override
  void dispose() {
    pressed.dispose();
    states.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lift =
        theme.extension<WorkspaceStyle>()?.neumorphic == true &&
        !MediaQuery.highContrastOf(context) &&
        widget.onPressed != null;
    final base = widget.secondary ? widget.tint.inTheme(context) : null;
    final style = lift
        ? (base ?? const ButtonStyle()).copyWith(
            elevation: const WidgetStatePropertyAll(0),
            minimumSize: const WidgetStatePropertyAll(Size(48, 48)),
            shape: const WidgetStatePropertyAll(StadiumBorder()),
          )
        : base;
    final button = widget.secondary
        ? OutlinedButton.icon(
            statesController: states,
            style: style,
            onPressed: widget.onPressed,
            icon: widget.icon,
            label: widget.label,
          )
        : FilledButton.icon(
            statesController: states,
            style: style,
            onPressed: widget.onPressed,
            icon: widget.icon,
            label: widget.label,
          );
    if (!lift) return button;
    return ValueListenableBuilder(
      valueListenable: pressed,
      child: button,
      builder: (context, current, child) => AnimatedContainer(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 120),
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          shadows: neuShadows(
            theme.brightness == Brightness.dark,
            depth: current ? .22 : 1,
          ),
        ),
        child: child,
      ),
    );
  }
}
