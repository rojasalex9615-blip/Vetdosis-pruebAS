import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/widgets/workspace_panel.dart';
import 'package:vetdosis_pro/modules/welcome/presentation/guided_start_screen.dart';
import 'package:vetdosis_pro/vet_ui/vet_theme.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('guided cards keep progress and navigation in Neu at 320 dp $brightness', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? opened;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(
          brightness: brightness,
          colorScheme: ColorScheme.fromSeed(seedColor: VetColors.brandAqua, brightness: brightness),
          extensions: [const WorkspaceStyle(neumorphic: true)],
        ),
        home: Scaffold(body: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: GuidedStartScreen(scope: 'mock-qa', onNavigate: (route) => opened = route),
        )),
      ));
      await tester.pumpAndSettle();
      final gradients = <String>{};
      for (var i = 0; i < guideSteps.length; i++) {
        final glyph = find.byKey(ValueKey('guide-masked-icon-$i'));
        expect(glyph, findsOneWidget);
        final clip = find.ancestor(of: glyph, matching: find.byType(ClipRRect)).first;
        final bounds = tester.getRect(glyph);
        final visible = bounds.intersect(tester.getRect(clip));
        expect(visible.width / bounds.width, inInclusiveRange(.45, .55));
        final ink = find.ancestor(of: glyph, matching: find.byWidgetPredicate(
          (w) => w is Ink && w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).gradient != null,
        )).first;
        final gradient = (tester.widget<Ink>(ink).decoration as BoxDecoration).gradient as LinearGradient;
        gradients.add(gradient.colors.toString());
      }
      expect(gradients.length, guideSteps.length);
      final first = find.byType(CheckboxListTile).first;
      await tester.ensureVisible(first);
      await tester.tap(first);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(first).value, isTrue);
      final button = find.text('Abrir').first;
      await tester.ensureVisible(button);
      await tester.tap(button);
      expect(opened, guideSteps.first.$3);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
