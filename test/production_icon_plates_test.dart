import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/core/widgets/contrast.dart';
import 'package:vetdosis_pro/core/widgets/accent_glow.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/production/presentation/production_menu.dart';
import 'package:vetdosis_pro/modules/production/presentation/production_dashboard.dart';
import 'package:vetdosis_pro/vet_ui/vet_components.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final tone in Brightness.values) {
      testWidgets('Production catalog plates and quick tools at $width / $tone', (tester) async {
        tester.view.physicalSize = Size(width, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({});
        final model = CoreViewModel(SettingsRepository(), const AppSettings(visualStyle: 'neu'));
        addTearDown(model.dispose);
        await tester.pumpWidget(MaterialApp(
          theme: VetDosisApp(model: model).theme(tone),
          home: Scaffold(body: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: ProductionMenu(
              member: const ClinicMembership(clinicId: 'demo', userId: 'demo', role: ClinicRole.admin, clinicName: 'DEMO'),
              onNavigate: (_) {},
            ),
          )),
        ));
        await tester.pumpAndSettle();
        final tools = find.byType(ProductionToolTile);
        expect(tools, findsNWidgets(3));
        expect(find.descendant(of: tools, matching: find.byType(VetIconBox)), findsNWidgets(3));
        final boxes = find.byWidgetPredicate((w) => w is VetIconBox && w.key is ValueKey<String> && (w.key as ValueKey<String>).value.startsWith('production-species-plate-'));
        expect(boxes, findsNWidgets(7));
        final selected = [for (final element in boxes.evaluate()) find.byWidget(element.widget),
          for(final element in find.descendant(of: tools, matching: find.byType(VetIconBox)).evaluate()) find.byWidget(element.widget)];
        for (final plate in selected) {
          final size = tester.getSize(plate);
          expect(size.width, size.height);
          final glyph = tester.widget<Icon>(find.descendant(of: plate, matching: find.byType(Icon)).first);
          final frame = tester.widget<Container>(find.descendant(of: plate, matching: find.byWidgetPredicate((w) => w is Container && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color != null)).first);
          final decoration = frame.decoration! as BoxDecoration;
          expect(decoration.borderRadius, isNotNull);
          expect(contrastRatio(glyph.color!, decoration.color!), greaterThanOrEqualTo(3));
          expect(glyph.shadows, isNotEmpty);
          final glow = find.descendant(of: plate, matching: find.byType(AccentGlow));
          expect(glow, findsOneWidget);
          expect(tester.widget<CustomPaint>(find.descendant(of: glow, matching: find.byType(CustomPaint)).first).painter, isNotNull);
          if (decoration.gradient case final RadialGradient gradient) {
            for (final color in gradient.colors) {
              expect(contrastRatio(glyph.color!, color), greaterThanOrEqualTo(3));
            }
          }
        }
        expect(tester.takeException(), isNull);
      });
    }
  }
}
