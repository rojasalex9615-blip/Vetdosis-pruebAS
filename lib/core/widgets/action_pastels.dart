import 'package:flutter/material.dart';

import 'neu_identity.dart';
import 'workspace_panel.dart';

/// Secondary actions retain their hue on graphite without a bright white plate.
enum ActionPastel {
  sky(0xffcde6ff, 0xff293e55),
  lilac(0xffdfd6fc, 0xff40365c),
  mint(0xffbdece4, 0xff203f40),
  peach(0xffffddc7, 0xff52382f);

  const ActionPastel(this.light, this.dark);
  final int light, dark;

  ButtonStyle style(bool isDark) {
    final base = Color(isDark ? dark : light);
    return neuButtonStyle(
      isDark,
      base: base,
      ink: isDark ? const Color(0xfff4f5ff) : neuInk,
    ).copyWith(
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled) ? null : base,
      ),
    );
  }

  ButtonStyle? inTheme(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<WorkspaceStyle>()?.neumorphic == true
        ? style(theme.brightness == Brightness.dark)
        : null;
  }
}
