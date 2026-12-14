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
  for (final (width, scale) in [(480.0, 1.0), (320.0, 2.0)]) {
    testWidgets(
      'Statistics periods fit ${width}px with text scale $scale',
      (t) async {
        t.view.physicalSize = Size(width, 850);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final model = FixedDashboard(ClinicRole.admin);
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: StatisticsPanel(model: model, statisticsOnly: true),
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final header = find.byKey(const ValueKey('statistics-period-line'));
        final segment = find.byType(SegmentedButton<StatisticsPeriod>);
        if (scale == 1) {
          expect(segment, findsOneWidget);
          expect(
            t.getCenter(find.text('Periodo')).dy,
            moreOrLessEquals(t.getCenter(segment).dy),
          );
          for (final label in ['Semana', 'Mes', 'Año']) {
            final finder = find.descendant(
              of: header,
              matching: find.text(label),
            );
            final text = t.widget<Text>(finder);
            expect(text.softWrap, isFalse);
            expect(text.maxLines, 1);
          }
          await t.tap(find.descendant(of: header, matching: find.text('Año')));
          await t.pumpAndSettle();
          expect(
            t.widget<SegmentedButton<StatisticsPeriod>>(segment).selected,
            {StatisticsPeriod.year},
          );
        } else {
          expect(segment, findsNothing);
          final compact = find.byTooltip('Periodo: Mes');
          expect(t.getSize(compact).height, greaterThanOrEqualTo(48));
          await t.tap(compact);
          await t.pumpAndSettle();
          for (final label in ['Semana', 'Mes', 'Año']) {
            expect(
              find.widgetWithText(PopupMenuItem<StatisticsPeriod>, label),
              findsOneWidget,
            );
          }
          await t.tap(find.widgetWithText(PopupMenuItem<StatisticsPeriod>, 'Año'));
          await t.pumpAndSettle();
          expect(find.byTooltip('Periodo: Año'), findsOneWidget);
        }
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
        model.dispose();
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
