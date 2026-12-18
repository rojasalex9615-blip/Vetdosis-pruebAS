import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/core/widgets/accent_glow.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/home_pilot.dart';
import 'package:vetdosis_pro/vet_ui/vet_components.dart';
import 'package:vetdosis_pro/vet_ui/vet_theme.dart';

void main() {
  test('Glow follows visual style in both brightness modes', () {
    for (final style in ['neu', 'standard']) {
      final core = CoreViewModel(
        SettingsRepository(),
        AppSettings(visualStyle: style),
      );
      for (final brightness in Brightness.values) {
        final theme = VetDosisApp(model: core).theme(brightness);
        expect(theme.extension<AccentGlowStyle>()?.enabled, style == 'neu');
      }
      core.dispose();
    }
  });

  test('Neu conserva el grafito y refuerza solo el halo oscuro', () {
    final core = CoreViewModel(
      SettingsRepository(),
      const AppSettings(visualStyle: 'neu'),
    );
    addTearDown(core.dispose);
    final app = VetDosisApp(model: core);
    final dark = app.theme(Brightness.dark);
    final light = app.theme(Brightness.light);
    expect(dark.scaffoldBackgroundColor, VetColors.darkCanvas);
    expect(dark.colorScheme.surface, VetColors.darkSurface);
    expect(
      accentGlowOpacity(Brightness.dark),
      greaterThan(accentGlowOpacity(Brightness.light) * 2),
    );
    expect(
      accentGlowBlur(Brightness.dark),
      greaterThan(accentGlowBlur(Brightness.light)),
    );
    final darkIndicator =
        dark.navigationBarTheme.indicatorShape! as GlowRoundedBorder;
    final lightIndicator =
        light.navigationBarTheme.indicatorShape! as GlowRoundedBorder;
    expect(
      darkIndicator.glow.a,
      closeTo(accentGlowOpacity(Brightness.dark), .01),
    );
    expect(
      lightIndicator.glow.a,
      closeTo(accentGlowOpacity(Brightness.light), .01),
    );
    expect(darkIndicator.blur, greaterThan(lightIndicator.blur));
    final darkButton = dark.filledButtonTheme.style!.elevation!;
    final lightButton = light.filledButtonTheme.style!.elevation!;
    expect(darkButton.resolve({}), greaterThan(lightButton.resolve({})!));
    expect(darkButton.resolve({WidgetState.disabled}), 0);
    expect(lightButton.resolve({WidgetState.disabled}), 0);
  });

  testWidgets('El halo repinta cuando cambia el brillo sin cambiar el tamaño', (
    tester,
  ) async {
    Future<void> show(Brightness brightness) => tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          brightness: brightness,
          extensions: const [AccentGlowStyle(enabled: true)],
        ),
        home: const Scaffold(
          body: Center(
            child: AccentGlow(
              color: Colors.cyan,
              child: SizedBox(width: 48, height: 48),
            ),
          ),
        ),
      ),
    );
    final paintFinder = find.descendant(
      of: find.byType(AccentGlow),
      matching: find.byType(CustomPaint),
    );
    await show(Brightness.light);
    await tester.pumpAndSettle();
    final light = tester.widget<CustomPaint>(paintFinder).painter!;
    final lightSize = tester.getSize(paintFinder);
    await show(Brightness.dark);
    await tester.pumpAndSettle();
    final dark = tester.widget<CustomPaint>(paintFinder).painter!;
    expect(dark.shouldRepaint(light), isTrue);
    expect(tester.getSize(paintFinder), lightSize);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Solo filtros activos y barras con citas reciben halo', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            brightness: brightness,
            extensions: const [AccentGlowStyle(enabled: true)],
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  VetChip(label: 'Activo', selected: true, onSelected: () {}),
                  VetChip(label: 'Inactivo', onSelected: () {}),
                  const VetChip(label: 'Deshabilitado', selected: true),
                  const HomeSummary(
                    metrics: [('Pacientes', '2', Icons.pets, Colors.teal)],
                    activity: [('Lun', 0), ('Mar', 1), ('Mié', 2)],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final entry in [
        ('Activo', true),
        ('Inactivo', false),
        ('Deshabilitado', false),
      ]) {
        final chip = find.ancestor(
          of: find.text(entry.$1),
          matching: find.byType(VetChip),
        );
        final halo = tester.widget<AccentGlow>(
          find.descendant(of: chip, matching: find.byType(AccentGlow)),
        );
        expect(halo.enabled, entry.$2);
      }
      final bars = tester
          .widgetList<AccentGlow>(
            find.descendant(
              of: find.byType(HomeSummary),
              matching: find.byType(AccentGlow),
            ),
          )
          .where((halo) => halo.radius == 9)
          .toList();
      expect(bars, hasLength(3));
      expect(bars.map((halo) => halo.enabled), [false, true, true]);
      expect(bars[2].emphasis, greaterThan(bars[1].emphasis));
      expect(bars[2].color, VetColors.violet);
      expect(bars[1].color, VetColors.turquoise);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Selection, disabled state and edits survive glow toggles', (
    tester,
  ) async {
    final chipKey = GlobalKey();
    var selected = false;
    var enabled = true;
    var glow = true;
    late StateSetter update;
    await tester.pumpWidget(
      StatefulBuilder(
        builder: (context, setState) {
          update = setState;
          return MaterialApp(
            theme: ThemeData(extensions: [AccentGlowStyle(enabled: glow)]),
            home: Scaffold(
              body: Column(
                children: [
                  const TextField(key: ValueKey('input')),
                  glowChip(
                    ChoiceChip(
                      key: chipKey,
                      label: const Text('Filtro'),
                      selected: selected,
                      onSelected: enabled
                          ? (value) => setState(() => selected = value)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    bool paintsHalo() =>
        tester
            .widget<CustomPaint>(
              find
                  .descendant(
                    of: find.byType(AccentGlow),
                    matching: find.byType(CustomPaint),
                  )
                  .first,
            )
            .painter !=
        null;
    final originalElement = chipKey.currentContext;
    expect(originalElement, isNotNull);
    expect(paintsHalo(), isFalse);
    await tester.enterText(find.byType(TextField), '12.5');
    await tester.tap(find.byType(ChoiceChip));
    await tester.pumpAndSettle();
    expect(selected, isTrue);
    expect(paintsHalo(), isTrue);
    update(() => glow = false);
    await tester.pumpAndSettle();
    expect(paintsHalo(), isFalse);
    expect(find.text('12.5'), findsOneWidget);
    expect(identical(chipKey.currentContext, originalElement), isTrue);
    expect(tester.widget<ChoiceChip>(find.byType(ChoiceChip)).selected, isTrue);
    update(() {
      glow = true;
      enabled = false;
    });
    await tester.pumpAndSettle();
    expect(paintsHalo(), isFalse);
    expect(tester.takeException(), isNull);
  });
}
