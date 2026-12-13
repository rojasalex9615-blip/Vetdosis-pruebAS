import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/presentation/rapid_commercial_dose.dart';

ManufacturerPauta variant({
  required String id,
  required String name,
  String unit = 'mL',
  String amount = '3',
  String presentation = 'Frasco ficticio',
  String species = 'Caninos',
  String status = 'pendiente',
}) => ManufacturerPauta.read({
  'id': id,
  'product_name': name,
  'manufacturer': 'Fabricante ficticio',
  'product_url': 'https://www.diccionarioveterinarioplm.com/$id',
  'presentation': presentation,
  'species': species,
  'dose_amount': amount,
  'dose_unit': unit,
  'dose_reference': 'por 1 kg de peso',
  'rule': 'proporcional al peso',
  'literal': '$amount $unit por 1 kg de peso.',
  'warnings': <String>[],
  'review_status': status,
});

Future<void> pump(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

Finder field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> dogs(WidgetTester tester) async {
  await tap(tester, find.byType(DropdownButtonFormField<String>));
  await tap(tester, find.text('Caninos').last);
}

Future<void> search(WidgetTester tester, String query) async {
  await tester.enterText(field('Buscar marca o fabricante'), query);
  await tester.pumpAndSettle();
}

Future<void> choose(WidgetTester tester, String name) async {
  await tap(tester, find.widgetWithText(ListTile, name));
}

Future<void> review(WidgetTester tester) =>
    tap(tester, find.byType(CheckboxListTile));

Finder get button =>
    find.widgetWithText(FilledButton, 'Calcular pauta comercial');

void main() {
  testWidgets(
    'selects the exact package variant, keeps its unit and requires review',
    (tester) async {
      final catalog = ManufacturerPautaCatalog([
        variant(id: 'a', name: 'Marca demo', presentation: 'Solución demo'),
        variant(
          id: 'b',
          name: 'Marca demo',
          presentation: 'Otra variante',
          amount: '5',
        ),
      ], '');
      final manual = TextEditingController();
      await pump(
        tester,
        RapidCommercialDose(
          bundled: catalog,
          channel: 'beta',
          weightController: manual,
          allowManualWeight: true,
        ),
      );
      await dogs(tester);
      await search(tester, 'Marca demo');
      expect(find.widgetWithText(ListTile, 'Marca demo'), findsNWidgets(2));
      expect(button, findsNothing);
      await tap(tester, find.textContaining('Solución demo'));
      expect(find.text('Presentación: Solución demo'), findsOneWidget);
      expect(
        find.text('Dato en revisión, no usar en pacientes'),
        findsOneWidget,
      );
      await tester.enterText(field('Peso comercial (kg)'), '10');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await review(tester);
      await tap(tester, button);
      expect(find.text('Resultado aritmético: 30 mL'), findsOneWidget);
      expect(find.text('Resultado aritmético: 50 mL'), findsNothing);

      await tester.ensureVisible(field('Peso comercial (kg)'));
      await tester.enterText(field('Peso comercial (kg)'), '11');
      await tester.pumpAndSettle();
      expect(find.textContaining('Resultado aritmético'), findsNothing);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      expect(manual.text, '11');
      await tester.pumpWidget(const SizedBox());
      manual.dispose();
    },
  );

  testWidgets('missing original unit is consultable but cannot calculate', (
    tester,
  ) async {
    final catalog = ManufacturerPautaCatalog([
      variant(id: 'a', name: 'Unidad perdida', unit: ''),
    ], '');
    await pump(tester, RapidCommercialDose(bundled: catalog, channel: 'beta'));
    await dogs(tester);
    await search(tester, 'Unidad perdida');
    await choose(tester, 'Unidad perdida');
    expect(find.textContaining('Solo consulta'), findsOneWidget);
    expect(button, findsNothing);
    expect(find.textContaining('Resultado aritmético'), findsNothing);
  });

  testWidgets('integration hides pending and does not open a calculation', (
    tester,
  ) async {
    final catalog = ManufacturerPautaCatalog([
      variant(id: 'a', name: 'Marca pendiente'),
      variant(id: 'b', name: 'Marca validada', status: 'validado'),
    ], '');
    await pump(
      tester,
      RapidCommercialDose(bundled: catalog, channel: 'integration'),
    );
    await dogs(tester);
    await search(tester, 'Marca');
    expect(find.widgetWithText(ListTile, 'Marca pendiente'), findsNothing);
    await choose(tester, 'Marca validada');
    expect(find.textContaining('Solo consulta'), findsOneWidget);
    expect(button, findsNothing);
  });

  testWidgets(
    'saved weight uses a matching species and rechecks source authorization',
    (tester) async {
      final catalog = ManufacturerPautaCatalog([
        variant(id: 'a', name: 'Marca demo', status: 'validado'),
        variant(id: 'c', name: 'Marca de revisión'),
        variant(id: 'b', name: 'Marca felina', species: 'Felinos'),
      ], '');
      final weight = TextEditingController(text: '10');
      var valid = false, checks = 0;
      Future<bool> validate() async {
        checks++;
        return valid;
      }

      Widget screen(Object id) => RapidCommercialDose(
        bundled: catalog,
        channel: 'beta',
        requiredSpecies: 'Perro',
        weightController: weight,
        weightIdentity: id,
        validateWeight: validate,
      );
      await pump(tester, screen('medición A'));
      await search(tester, 'Marca');
      expect(find.widgetWithText(ListTile, 'Marca felina'), findsNothing);
      await choose(tester, 'Marca de revisión');
      expect(button, findsNothing);
      expect(
        find.text('Dato en revisión, no usar en pacientes'),
        findsOneWidget,
      );
      await search(tester, 'Marca demo');
      await choose(tester, 'Marca demo');
      expect(field('Peso comercial (kg)'), findsNothing);
      await review(tester);
      await tap(tester, button);
      expect(
        find.textContaining('No se pudo confirmar el peso'),
        findsOneWidget,
      );
      expect(find.textContaining('Resultado aritmético'), findsNothing);
      valid = true;
      await tap(tester, button);
      expect(find.text('Resultado aritmético: 30 mL'), findsOneWidget);
      expect(checks, 2);
      await pump(tester, screen('medición B'));
      expect(find.textContaining('Resultado aritmético'), findsNothing);
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.pumpWidget(const SizedBox());
      weight.dispose();
    },
  );
}
