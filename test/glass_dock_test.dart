import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/core/widgets/accent_glow.dart';
import 'package:vetdosis_pro/core/widgets/contrast.dart';
import 'package:vetdosis_pro/core/widgets/glass_surface.dart';
import 'package:vetdosis_pro/modules/ai/presentation/assistant_host.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/doses/presentation/calculation_quick_actions.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/home_pilot.dart';
import 'package:vetdosis_pro/vet_ui/vet_theme.dart';
import 'package:vetdosis_pro/vet_ui/vet_components.dart';

void main() {
  ThemeData tema(Brightness brightness, {String style = 'neu'}) {
    final core = CoreViewModel(
      SettingsRepository(),
      AppSettings(visualStyle: style),
    );
    addTearDown(core.dispose);
    return VetDosisApp(model: core).theme(brightness);
  }

  test('Neu unifies popup corners in both brightness modes', () {
    for (final brightness in Brightness.values) {
      final theme = tema(brightness);
      expect(theme.popupMenuTheme.shape, neuPopupShape);
      expect(theme.menuTheme.style!.shape!.resolve({}), neuPopupShape);
      expect(
        theme.dropdownMenuTheme.menuStyle!.shape!.resolve({}),
        neuPopupShape,
      );
      final classic = tema(brightness, style: 'standard');
      expect(classic.popupMenuTheme.shape, isNull);
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets('Quick actions float over a blurred surface in $brightness', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 760);
      addTearDown(tester.view.reset);
      CalculationQuickAction? result;
      await tester.pumpWidget(
        MaterialApp(
          theme: tema(brightness),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  result = await showCalculationQuickActions(
                    context,
                    actions: {
                      CalculationQuickAction.arithmetic,
                      CalculationQuickAction.clinicalTools,
                    },
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      final surface = find.byType(GlassSurface);
      expect(tester.widget<GlassSurface>(surface).floating, isTrue);
      final rect = tester.getRect(surface);
      expect(rect.left, greaterThan(0));
      expect(rect.right, lessThan(360));
      expect(rect.bottom, lessThan(760));
      expect(
        find.descendant(of: surface, matching: find.byType(BackdropFilter)),
        findsOneWidget,
      );
      await tester.tap(find.text('Operaciones de dosis'));
      await tester.pumpAndSettle();
      expect(result, CalculationQuickAction.arithmetic);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Pastel claro y brillo interior oscuro conservan contraste', (
    tester,
  ) async {
    const accent = Color(0xFF28D7D1);
    for (final brightness in Brightness.values) {
      final theme = tema(brightness);
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Row(
              children: [
                const VetIconBox(icon: Icons.pets, accent: accent),
                SizedBox(
                  width: 160,
                  child: VetModuleTile(
                    title: 'Pacientes',
                    icon: Icons.person,
                    accent: accent,
                    highContrastIcon: true,
                    onTap: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final (icon, alpha) in [(Icons.pets, .18), (Icons.person, .15)]) {
        final finder = find.byIcon(icon);
        final glyph = tester.widget<Icon>(finder);
        final plate = tester.widget<Container>(
          find.ancestor(
            of: finder,
            matching: find.byWidgetPredicate(
              (widget) => widget is Container &&
                  widget.constraints?.maxWidth == 44 &&
                  widget.constraints?.maxHeight == 44,
            ),
          ),
        );
        final plateColor = (plate.decoration! as BoxDecoration).color!;
        if (brightness == Brightness.dark) {
          final original = Color.alphaBlend(
            accent.withValues(alpha: alpha),
            theme.colorScheme.surface,
          );
          expect(plateColor, original);
          final glow = (plate.decoration! as BoxDecoration).gradient! as RadialGradient;
          expect(glow.colors.last, original);
          expect(glow.colors.first.computeLuminance(), greaterThan(original.computeLuminance()));
          for (final color in glow.colors) {
            expect(contrastRatio(glyph.color!, color), greaterThanOrEqualTo(3));
          }
          expect(glyph.color, readableOn(vividAccent(accent), original));
        } else {
          expect((plate.decoration! as BoxDecoration).gradient, isNull);
          expect(
            plateColor,
            Color.alphaBlend(
              accent.withValues(alpha: .26),
              theme.colorScheme.surface,
            ),
          );
          expect(contrastRatio(glyph.color!, plateColor), greaterThanOrEqualTo(3));
        }
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Tinted actions and glass-look summary keep neutral cards neutral', (
    tester,
  ) async {
    for (final brightness in Brightness.values) {
      for (final style in ['neu', 'standard']) {
        final theme = tema(brightness, style: style);
        var taps = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    const VetCard(
                      key: ValueKey('neutral'),
                      child: Text('Ficha clínica'),
                    ),
                    VetModuleTile(
                      key: const ValueKey('enabled'),
                      title: 'Ventas',
                      icon: Icons.shopping_cart,
                      accent: VetColors.purple,
                      onTap: () => taps++,
                    ),
                    const VetModuleTile(
                      key: ValueKey('disabled'),
                      title: 'No disponible',
                      icon: Icons.lock,
                      onTap: null,
                    ),
                    HomeModuleGrid(
                      actions: const [('Agenda', 'Agenda')],
                      onNavigate: (_) => taps++,
                    ),
                    const HomeSummary(metrics: []),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final accentInk = find.descendant(
          of: find.byKey(const ValueKey('enabled')),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Ink &&
                widget.decoration is BoxDecoration &&
                (widget.decoration! as BoxDecoration).gradient != null,
          ),
        );
        final neu = style == 'neu';
        expect(accentInk, neu ? findsOneWidget : findsNothing);
        if (neu) {
          final decoration =
              tester.widget<Ink>(accentInk).decoration! as BoxDecoration;
          final gradient = decoration.gradient! as LinearGradient;
          for (final color in gradient.colors) {
            expect(
              contrastRatio(theme.colorScheme.onSurfaceVariant, color),
              greaterThanOrEqualTo(4.5),
            );
            expect(
              contrastRatio(theme.colorScheme.onSurface, color),
              greaterThanOrEqualTo(4.5),
            );
          }
          expect(gradient.colors.first, isNot(theme.colorScheme.surface));
        }

        for (final key in ['neutral', 'disabled']) {
          expect(
            find.descendant(
              of: find.byKey(ValueKey(key)),
              matching: find.byWidgetPredicate(
                (widget) =>
                    widget is Ink &&
                    widget.decoration is BoxDecoration &&
                    (widget.decoration! as BoxDecoration).gradient != null,
              ),
            ),
            findsNothing,
          );
        }

        for (final type in [HomeModuleGrid, HomeSummary]) {
          final tinted = find.descendant(
            of: find.byType(type),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Container &&
                  widget.decoration is BoxDecoration &&
                  (widget.decoration! as BoxDecoration).gradient != null,
            ),
          );
          expect(tinted, neu && type == HomeSummary ? findsOneWidget : findsNothing);
          if (type == HomeModuleGrid) {
            final grid = find.byType(HomeModuleGrid);
            final card = tester.widget<HomeSurface>(find.descendant(of: grid,matching:find.byType(HomeSurface)));
            expect(card.accent,isNull);
            expect(find.descendant(of:grid,matching:find.byType(VetIconBox)),findsOneWidget);
          }
        }
        await tester.tap(find.text('Ventas'));
        await tester.ensureVisible(find.text('Agenda'));
        await tester.tap(find.text('Agenda'));
        expect(taps, 2);
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('Assistant bubble and chat stay above an extended-body dock', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'assistant.ui.v1.dock': '{"integrated":true}',
    });
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: tema(Brightness.dark),
        home: AssistantHost(
          scope: 'dock',
          module: 'Inicio',
          openMain: () {},
          chat: const Text('Asistente de prueba'),
          child: Scaffold(
            extendBody: true,
            body: const AssistantStage(
              reserveDock: true,
              child: SizedBox.expand(),
            ),
            bottomNavigationBar: GlassDock(
              child: NavigationBar(
                backgroundColor: Colors.transparent,
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.home), label: 'Inicio'),
                  NavigationDestination(icon: Icon(Icons.more_horiz), label: 'Más'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final bubble = find.byKey(const ValueKey('assistant-bubble'));
    expect(bubble, findsOneWidget);
    final glass = find.descendant(
      of: find.byType(GlassDock),
      matching: find.byType(GlassSurface),
    );
    final dockTop = tester.getRect(glass).top;
    await tester.drag(bubble, const Offset(0, 500));
    await tester.pumpAndSettle();
    expect(tester.getRect(bubble).bottom, lessThanOrEqualTo(dockTop));
    await tester.tap(bubble);
    await tester.pumpAndSettle();
    expect(find.text('Asistente de prueba'), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('assistant-chat'))).bottom,
      lessThanOrEqualTo(dockTop),
    );
    expect(tester.takeException(), isNull);
  });
}
