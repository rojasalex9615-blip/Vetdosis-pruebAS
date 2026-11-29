import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/glass_surface.dart';
import 'package:vetdosis_pro/core/widgets/glow_period_selector.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/statistics_screen.dart';
import 'dashboard_round2_test.dart' show FixedDashboard;

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
      'Compact periods select ranges and clear to all in $brightness',
      (t) async {
        t.view.physicalSize = const Size(320, 750);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        ViewPeriod? selected = ViewPeriod.today;
        await t.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(
                  textScaler: TextScaler.linear(
                    brightness == Brightness.dark ? 1.6 : 1,
                  ),
                ),
                child: StatefulBuilder(
                  builder: (context, update) => GlowPeriodSelector(
                    value: selected,
                    allowAll: true,
                    onChanged: (v) => update(() => selected = v),
                  ),
                ),
              ),
            ),
          ),
        );
        final button = find.byType(PopupMenuButton<int>);
        expect(t.getSize(button).height, greaterThanOrEqualTo(48));
        if (brightness == Brightness.light) {
          expect(t.getSize(find.byType(GlassSurface)).height, lessThan(40));
        }
        for (final period in [
          ViewPeriod.week,
          ViewPeriod.month,
          ViewPeriod.sixMonths,
          ViewPeriod.today,
        ]) {
          await t.tap(button);
          await t.pumpAndSettle();
          await t.tap(find.text(period.label).last);
          await t.pumpAndSettle();
          expect(selected, period);
        }
        await t.tap(button);
        await t.pumpAndSettle();
        await t.tap(find.text('Todas las consultadas').last);
        await t.pumpAndSettle();
        expect(selected, isNull);
        expect(t.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'Production statistics stay scoped and do not expose M15 labels',
    (t) async {
      final model = FixedDashboard(ClinicRole.admin);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatisticsPanel(model: model, statisticsOnly: true),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Producción'), findsNothing);
      expect(find.textContaining('M15'), findsNothing);
      final production = find.widgetWithText(
        ChoiceChip,
        ClinicalBranch.production.label,
      );
      await t.ensureVisible(production);
      await t.tap(production);
      await t.pumpAndSettle();
      expect(find.text('Producción'), findsOneWidget);
      expect(find.text('Producción no disponible.'), findsOneWidget);
      expect(find.textContaining('M15'), findsNothing);
      await t.pumpWidget(const SizedBox());
      model.dispose();
    },
  );
}
