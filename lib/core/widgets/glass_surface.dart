import 'dart:ui';
import 'package:flutter/material.dart';

import '../../vet_ui/vet_theme.dart';
import 'workspace_panel.dart';

/// The same rounded corners for Neu selectors and popup menus.
const neuPopupRadius = BorderRadius.all(Radius.circular(22));
const neuPopupShape = RoundedRectangleBorder(borderRadius: neuPopupRadius);

BorderRadius? neuDropdownRadius(BuildContext context) =>
    Theme.of(context).extension<WorkspaceStyle>()?.neumorphic == true
    ? neuPopupRadius
    : null;

/// Shared translucent surface. The label and interaction remain ordinary widgets.
class GlassSurface extends StatelessWidget {
  const GlassSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.radius = 20,
    this.floating = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool floating;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final corners = BorderRadius.circular(radius);
    final surface = ClipRRect(
      borderRadius: corners,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                dark
                    ? (floating
                          ? VetColors.darkSurface.withValues(alpha: .86)
                          : const Color(0xD6272832))
                    : const Color(0xC2F8FAFF),
                dark
                    ? (floating
                          ? VetColors.darkRaised.withValues(alpha: .79)
                          : const Color(0xC732303F))
                    : const Color(0xB8E5EAF8),
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(
                alpha: dark ? (floating ? .17 : .14) : (floating ? .65 : .5),
              ),
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
    if (!floating) return surface;
    // Paint the lift outside the clipped backdrop, not on top of its text.
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: corners,
        boxShadow: [
          BoxShadow(
            color: dark ? Colors.black38 : const Color(0x2674809C),
            offset: const Offset(0, 5),
            blurRadius: 18,
          ),
        ],
      ),
      child: surface,
    );
  }
}

/// Rounded floating dock retaining the real NavigationBar and its semantics.
class GlassDock extends StatelessWidget {
  const GlassDock({super.key, required this.child, this.raised = false});
  final bool raised;
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Stack(
            children: [
              Positioned.fill(
                top: raised ? 12 : 0,
                child: const GlassSurface(
                  radius: 40,
                  floating: true,
                  padding: EdgeInsets.zero,
                  child: SizedBox.expand(),
                ),
              ),
              child,
            ],
          ),
        ),
      ),
    ),
  );
}

/// Keep native dialog focus, dismissal, return values and accessibility.
Future<T?> showGlassDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
}) {
  final theme = Theme.of(context);
  final neu = theme.extension<WorkspaceStyle>()?.neumorphic == true;
  final reduced = MediaQuery.disableAnimationsOf(context);
  if (!neu || MediaQuery.highContrastOf(context)) {
    return showDialog<T>(
      barrierDismissible: barrierDismissible,
      context: context,
      builder: builder,
    );
  }
  final dark = theme.brightness == Brightness.dark;
  return showDialog<T>(
    barrierDismissible: barrierDismissible,
    context: context,
    animationStyle: reduced ? AnimationStyle.noAnimation : null,
    builder: (dialogContext) {
      final animation = ModalRoute.of(dialogContext)!.animation!;
      return AnimatedBuilder(
        animation: animation,
        child: DialogTheme(
          data: theme.dialogTheme.copyWith(
            backgroundColor: theme.colorScheme.surface.withValues(
              alpha: dark ? .94 : .91,
            ),
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
              side: BorderSide(
                color: Colors.white.withValues(alpha: dark ? .19 : .8),
              ),
            ),
          ),
          child: Builder(builder: builder),
        ),
        builder: (context, child) {
          final blur = 8.0 * (reduced ? 1.0 : animation.value);
          return ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: child,
            ),
          );
        },
      );
    },
  );
}
