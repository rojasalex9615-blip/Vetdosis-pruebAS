import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/anesthesia/presentation/anesthesia_screen.dart';
import 'package:vetdosis_pro/modules/exotics/domain/exotic_reference.dart';
import 'package:vetdosis_pro/modules/exotics/presentation/exotic_species_glyph.dart';
import 'package:vetdosis_pro/modules/exotics/presentation/exotics_menu.dart';

void main() {
  test('Each cited species has a different original vector glyph', () {
    final kinds = exoticSpecies.map(ExoticSpeciesGlyphKind.forName).toList();
    expect(kinds, isNot(contains(null)));
    expect(kinds.toSet().length, exoticSpecies.length);
  });

  testWidgets('Reference cards carry distinct glyphs, labels and navigation', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: const ExoticsMenu())),
    ));
    await tester.pumpAndSettle();
    for (final name in exoticSpecies) {
      final icon = find.byKey(ValueKey('reference-species-$name'));
      expect(icon, findsOneWidget);
      expect(tester.widget<ExoticSpeciesGlyph>(icon).kind,
          ExoticSpeciesGlyphKind.forName(name));
    }
    await tester.ensureVisible(find.text('Chinchilla'));
    await tester.tap(find.text('Chinchilla'));
    await tester.pumpAndSettle();
    final icon = find.byKey(const ValueKey('reference-species-Chinchilla'));
    expect(tester.widget<ExoticSpeciesGlyph>(icon).kind,
        ExoticSpeciesGlyphKind.chinchilla);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ASA chips edit only the existing field and never assign by default', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: AnesthesiaScreen(patientName: 'DEMO', species: 'Canino', weight: '12'),
    ));
    final field = find.widgetWithText(TextField, 'Clasificación ASA (criterio MVZ)');
    await tester.scrollUntilVisible(field, 300, scrollable: find.byType(Scrollable).first);
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    final chip = find.widgetWithText(ChoiceChip, 'ASA III');
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, 'III');
    expect(tester.widget<TextField>(field).readOnly, isFalse);
    await tester.enterText(field, 'III; criterio particular registrado');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'ASA IV'), findsNothing);
    expect(tester.widget<TextField>(field).controller!.text, 'III; criterio particular registrado');
    expect(tester.takeException(), isNull);
  });
}
