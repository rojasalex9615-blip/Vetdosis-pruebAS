import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/contrast.dart';
import 'package:vetdosis_pro/core/widgets/workspace_panel.dart';
import 'package:vetdosis_pro/modules/welcome/domain/product_catalog.dart';
import 'package:vetdosis_pro/modules/welcome/presentation/launch_catalog_panel.dart';
import 'package:vetdosis_pro/vet_ui/vet_components.dart';
import 'package:vetdosis_pro/vet_ui/vet_theme.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('Neu roadmap uses distinct icons at 320 px $brightness', (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(
          brightness: brightness,
          extensions: [const WorkspaceStyle(neumorphic: true)],
        ),
        home: const Scaffold(body: SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: LaunchCatalogPanel(),
        )),
      ));
      expect(find.text('Plan Hospital'), findsOneWidget);
      final icons = tester.widgetList<VetIconBox>(find.descendant(
        of: find.byType(LaunchRoadmap), matching: find.byType(VetIconBox),
      ));
      expect(icons.map((box) => box.icon).toSet().length, comingSoonFeatures.length);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Launch prices and expandable features remain readable in Neu $brightness', (tester) async {
      tester.view.physicalSize = const Size(320, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final theme = ThemeData(
        brightness: brightness,
        colorScheme: ColorScheme.fromSeed(seedColor: VetColors.purple, brightness: brightness),
        extensions: [const WorkspaceStyle(neumorphic: true)],
      );
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: const Scaffold(body: SingleChildScrollView(
          padding: EdgeInsets.all(20),
          child: LaunchCatalogPanel(showRoadmap: false),
        )),
      ));
      final cards = find.byWidgetPredicate((widget) =>
          widget is VetCard && widget.glassPanel);
      expect(cards, findsNWidgets(launchOffers.length + 1));
      final free = find.ancestor(of: find.text('Gratis'), matching: cards);
      expect(free, findsOneWidget);
      expect(find.descendant(of: free, matching: find.text(r'$0 MXN/mes')), findsOneWidget);
      expect(find.descendant(of: free, matching: find.textContaining('250 MiB')), findsOneWidget);
      expect(find.textContaining('15 días de prueba'), findsOneWidget);
      expect(find.textContaining('primeras 50 activaciones'), findsOneWidget);
      expect(find.textContaining('La prueba y los cobros aún no están activos'), findsOneWidget);
      final accents = tester.widgetList<VetCard>(cards).map((card) => card.accent).toSet();
      expect(accents.length, launchOffers.length);
      final context = tester.element(cards.first);
      for (final accent in accents) {
        final finish = vetAccentSurfaceStyle(context, accent, panel: true);
        expect(finish, isNotNull);
        for (final color in finish!.gradient.colors) {
          expect(contrastRatio(theme.colorScheme.onSurface, color), greaterThanOrEqualTo(4.5));
          expect(contrastRatio(theme.colorScheme.onSurfaceVariant, color), greaterThanOrEqualTo(4.5));
        }
      }
      for (final offer in launchOffers) {
        expect(find.text(offer.name), findsOneWidget);
        expect(find.text('\$${offer.launchPesos} MXN/mes'), findsOneWidget);
      }
      final expansion = find.text('Qué incluye').first;
      await tester.ensureVisible(expansion);
      await tester.tap(expansion);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text(launchOffers.first.features.first), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('Classic launch cards remain neutral', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(extensions: [const WorkspaceStyle(neumorphic: false)]),
      home: const Scaffold(body: SingleChildScrollView(child: LaunchCatalogPanel(showRoadmap: false))),
    ));
    expect(find.byType(VetCard), findsNothing);
    expect(find.byType(Card), findsNWidgets(launchOffers.length + 2));
    expect(find.text('Gratis'), findsOneWidget);
    expect(find.text(r'$0 MXN/mes'), findsOneWidget);
    for (final offer in launchOffers) {
      expect(find.text(offer.name), findsOneWidget);
    }
    expect(find.text('Plan Hospital · Próximamente'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
