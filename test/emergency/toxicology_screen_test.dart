import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/domain/toxicology_catalog.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/toxicology_screen.dart';

ToxicologyCatalog _syntheticCatalog() => ToxicologyCatalog([
      ToxicologyVariant(
        id: 'allium-canino-001',
        agent: 'Allium cepa',
        species: 'Canino',
        source: 'Manual UAM 2021',
        locator: 'p. 62',
        sourceContrast: 'Coincide con Merck',
        clinicalReview: 'Pendiente',
        context: 'Experimental',
        details: {'Dosis toxica': '15-30 g/kg'},
        aliases: ['Cebolla', 'Allium'],
      ),
      ToxicologyVariant(
        id: 'metilxantinas-canino-001',
        agent: 'Teobromina',
        species: 'Canino',
        source: 'Manual UAM 2021',
        locator: 'p. 78',
        sourceContrast: 'Coincide con Vivas Garay',
        clinicalReview: 'Pendiente',
        details: {'Dosis toxica': '100-200 mg/kg'},
        aliases: ['Chocolate', 'Metilxantinas'],
      ),
    ]);

void main() {
  group('ToxicologyScreen', () {
    testWidgets('muestra boton de consulta cuando hay catalogo', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ToxicologyScreen(
          species: 'Canino',
          catalog: _syntheticCatalog(),
        ),
      ));
      expect(find.text('Consultar referencias toxicológicas'), findsOneWidget);
    });

    testWidgets('muestra aviso cuando no hay catalogo', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: ToxicologyScreen(species: 'Canino'),
      ));
      expect(find.textContaining('no disponible'), findsOneWidget);
      expect(find.text('Consultar referencias toxicológicas'), findsNothing);
    });

    testWidgets('busca y muestra fuente en resultados', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ToxicologyScreen(
          species: 'Canino',
          catalog: _syntheticCatalog(),
        ),
      ));
      await tester.tap(find.text('Consultar referencias toxicológicas'));
      await tester.pumpAndSettle();
      expect(find.text('Allium cepa'), findsOneWidget);
      expect(find.text('Teobromina'), findsOneWidget);
      await tester.tap(find.text('Allium cepa'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Manual UAM 2021'), findsWidgets);
    });

    testWidgets('filtrar por texto reduce resultados', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ToxicologyScreen(
          species: 'Canino',
          catalog: _syntheticCatalog(),
        ),
      ));
      await tester.tap(find.text('Consultar referencias toxicológicas'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'teobr');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Teobromina'), findsOneWidget);
      expect(find.text('Allium cepa'), findsNothing);
    });

    testWidgets('la consulta no altera el formulario', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ToxicologyScreen(
          species: 'Canino',
          catalog: _syntheticCatalog(),
        ),
      ));
      final firstField = find.byType(TextField).first;
      await tester.enterText(firstField, 'Chocolate para perros');
      await tester.pump();
      await tester.tap(find.text('Consultar referencias toxicológicas'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      final controller = tester.widget<TextField>(firstField).controller;
      expect(controller?.text, 'Chocolate para perros');
    });

    testWidgets('especie sin variantes muestra vacio', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: ToxicologyScreen(
          species: 'Felino',
          catalog: _syntheticCatalog(),
        ),
      ));
      await tester.tap(find.text('Consultar referencias toxicológicas'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Sin resultados'), findsOneWidget);
    });
  });
}
