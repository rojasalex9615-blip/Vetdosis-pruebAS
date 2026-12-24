import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/widgets/workspace_panel.dart';
import 'package:vetdosis_pro/modules/welcome/presentation/guided_start_screen.dart';
import 'package:vetdosis_pro/vet_ui/vet_components.dart';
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
      final cards = find.byWidgetPredicate((w) => w is VetCard && w.watermarkIcon != null);
      expect(cards, findsNWidgets(guideSteps.length));
      expect(tester.widgetList<VetCard>(cards).map((c) => c.accent).toSet().length, guideSteps.length);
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
