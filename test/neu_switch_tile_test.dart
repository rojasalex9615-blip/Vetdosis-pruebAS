import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/neu_controls.dart';
import 'package:vetdosis_pro/core/widgets/workspace_panel.dart';

void main() {
  testWidgets(
    'Neu switch handles row tap and drag once, with accessible fallback',
    (t) async {
      var value = false;
      int calls = 0;
      Future<void> show({bool contrast = false, bool enabled = true}) =>
          t.pumpWidget(
            MaterialApp(
              theme: ThemeData(
                extensions: const [WorkspaceStyle(neumorphic: true)],
              ),
              home: MediaQuery(
                data: MediaQueryData(
                  highContrast: contrast,
                  disableAnimations: true,
                ),
                child: Scaffold(
                  body: StatefulBuilder(
                    builder: (_, update) => NeuSwitchTile(
                      title: const Text('Burbuja'),
                      value: value,
                      onChanged: !enabled
                          ? null
                          : (next) => update(() {
                              calls++;
                              value = next;
                            }),
                    ),
                  ),
                ),
              ),
            ),
          );
      await show();
      await t.tap(find.text('Burbuja'));
      await t.pumpAndSettle();
      expect(value, isTrue);
      await t.drag(find.byType(Switch), const Offset(-60, 0));
      await t.pumpAndSettle();
      expect(value, isFalse);
      expect(calls, 2);
      await show(contrast: true);
      expect(find.byType(SwitchListTile), findsOneWidget);
      await show(enabled: false);
      await t.tap(find.text('Burbuja'));
      expect(calls, 2);
    },
  );
}
