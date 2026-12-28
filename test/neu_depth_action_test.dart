import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/neu_depth_action.dart';
import 'package:vetdosis_pro/core/widgets/neu_identity.dart';
import 'package:vetdosis_pro/core/widgets/workspace_panel.dart';

void main() {
  testWidgets('Changes between busy and enabled do not rebuild during layout', (
    t,
  ) async {
    for (final busy in [true, false, true]) {
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            extensions: const [WorkspaceStyle(neumorphic: true)],
          ),
          home: Scaffold(
            body: NeuDepthAction(
              label: const Text('Agendar cita'),
              icon: const Icon(Icons.add),
              onPressed: busy ? null : () {},
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Agendar cita'),
            )
            .enabled,
        !busy,
      );
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets('Depth 1 recedes on press in $brightness', (t) async {
      var calls = 0;
      final dark = brightness == Brightness.dark;
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            brightness: brightness,
            extensions: const [WorkspaceStyle(neumorphic: true)],
          ),
          home: Scaffold(
            body: Center(
              child: NeuDepthAction(
                label: const Text('Actualizar'),
                icon: const Icon(Icons.refresh),
                secondary: dark,
                onPressed: () => calls++,
              ),
            ),
          ),
        ),
      );
      List<BoxShadow>? lift() => t
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .map((w) => w.decoration)
          .whereType<ShapeDecoration>()
          .first
          .shadows;
      expect(lift(), neuShadows(dark, depth: 1));
      final gesture = await t.startGesture(
        t.getCenter(find.text('Actualizar')),
      );
      await t.pump(const Duration(milliseconds: 200));
      await t.pumpAndSettle();
      expect(lift(), neuShadows(dark, depth: .22));
      await gesture.up();
      await t.pumpAndSettle();
      expect(lift(), neuShadows(dark, depth: 1));
      expect(calls, 1);
    });
  }
}
