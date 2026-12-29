import 'neu_controls.dart';
import 'workspace_panel.dart';
import '../../vet_ui/vet_components.dart' show VetIconBox;
import 'package:flutter/material.dart';
import '../../vet_ui/vet_icons.dart';

enum DecisionKind { confirm, save, delete, discard, archive }

class DecisionDialog extends StatelessWidget {
  const DecisionDialog({
    super.key,
    required this.title,
    this.content,
    required this.accept,
    this.cancel = 'Cancelar',
    this.kind = DecisionKind.confirm,
  });

  final Widget title;
  final Widget? content;
  final String accept, cancel;
  final DecisionKind kind;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final neu =
        Theme.of(context).extension<WorkspaceStyle>()?.neumorphic == true &&
        !MediaQuery.highContrastOf(context);
    final destructive =
        kind == DecisionKind.delete || kind == DecisionKind.discard;
    final accent = destructive ? scheme.error : scheme.primary;
    final icon = switch (kind) {
      DecisionKind.delete => VetIcons.trash,
      DecisionKind.discard => VetIcons.warningTriangle,
      DecisionKind.save => VetIcons.save,
      DecisionKind.confirm => VetIcons.checkCircle,
      DecisionKind.archive => VetIcons.info,
    };
    final action = FilledButton(
      onPressed: () => Navigator.pop(context, true),
      child: Text(accept, textAlign: TextAlign.center),
    );
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      shape: neu
          ? NeuRim(
              scheme.brightness == Brightness.dark,
              borderRadius: BorderRadius.circular(26),
              side: BorderSide(color: accent.withValues(alpha: .35)),
            )
          : RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
              side: BorderSide(color: accent.withValues(alpha: .18)),
            ),
      backgroundColor: scheme.surface.withValues(alpha: .98),
      icon: neu
          ? Center(
              child: VetIconBox(
                icon: icon,
                accent: accent,
                size: 54,
                softGlyphGlow: true,
              ),
            )
          : Center(
              child: Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: RadialGradient(
                    radius: .8,
                    colors: [
                      accent.withValues(alpha: .22),
                      accent.withValues(alpha: .06),
                    ],
                  ),
                  border: Border.all(color: accent.withValues(alpha: .16)),
                  boxShadow: [
                    BoxShadow(
                      color: accent.withValues(alpha: .09),
                      blurRadius: 16,
                    ),
                  ],
                ),
                child: Icon(icon, color: accent, size: 26),
              ),
            ),
      title: title,
      content: content,
      actionsOverflowButtonSpacing: 8,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(cancel, textAlign: TextAlign.center),
        ),
        // El degradado Neu se dibuja por encima del color del botón.
        if (destructive)
          FilledButtonTheme(
            data: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
            ),
            child: action,
          )
        else
          action,
      ],
    );
  }
}
