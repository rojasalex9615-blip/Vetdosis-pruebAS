import 'package:flutter/material.dart';
import '../../modules/core/presentation/core_view_model.dart';

class WorkAreaTile extends StatelessWidget {
  const WorkAreaTile({
    super.key,
    required this.branch,
    required this.selected,
    required this.onTap,
  });
  final ClinicalBranch branch;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final ink = dark ? const Color(0xff64eee0) : const Color(0xff006f70);
    final aqua = dark ? const Color(0xff53efda) : const Color(0xff12aaa9);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: selected ? 1.0 : 0.0),
      duration: reduce ? Duration.zero : const Duration(milliseconds: 420),
      curve: Curves.easeInOutCubic,
      builder: (context, t, child) => Container(
        decoration: BoxDecoration(
          color: aqua.withValues(alpha: t * .08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: aqua.withValues(alpha: .8 * t), width: 1.4),
        ),
        child: Material(
          color: Colors.transparent,
          child: ListTile(
            dense: true,
            minTileHeight: 48,
            minLeadingWidth: 24,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            leading: Transform.scale(
              scale: 1 + .1 * t,
              child: Icon(
                branch.icon,
                color: Color.lerp(scheme.onSurfaceVariant, ink, t),
                shadows: [
                  Shadow(
                    color: aqua.withValues(alpha: (dark ? .55 : .18) * t),
                    blurRadius: 12,
                  ),
                ],
              ),
            ),
            title: Text(
              branch.label,
              style: TextStyle(
                color: Color.lerp(scheme.onSurface, ink, t),
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            selected: selected,
            trailing: selected ? Icon(Icons.check_rounded, color: ink) : null,
            onTap: onTap,
          ),
        ),
      ),
    );
  }
}
