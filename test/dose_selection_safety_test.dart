import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/presentation/farmacologico_dose_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/rapid_documented_dose_screen.dart';
import 'recorded_weight_calculation_test.dart' show measured;

final catalog = FarmacologicoCatalog.parse('''
{"schema_version":1,"version":"test","farmacos":[
  {"id":"a","principio_activo":"Agente A"},
  {"id":"b","principio_activo":"Agente B"}],
"dosis":[
  {"id":"a1","id_farmaco":"a","especies":["Perro","Gato"],"indicacion":"Primera",
  "dosis_original":"2 mg/kg","unidad_original":"mg/kg","dosis_min":"2","base_calculo":"masa"},
  {"id":"a2","id_farmaco":"a","especies":["Perro"],"indicacion":"Segunda",
  "dosis_original":"4","unidad_original":"mg/kg","dosis_min":"4","base_calculo":"masa"},
  {"id":"b1","id_farmaco":"b","especies":["Perro"],"indicacion":"Sin unidad",
  "dosis_original":"2","dosis_min":"2","base_calculo":"masa"}]}
''');

Future<void> open(WidgetTester t, Widget child) async {
  t.view.physicalSize = const Size(360, 1900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await t.pumpAndSettle();
}

Future<void> choose(WidgetTester t, String text) async {
  await t.tap(find.text(text).last);
  await t.pumpAndSettle();
}

Future<void> species(WidgetTester t, String value) async {
  await t.tap(find.byType(DropdownButtonFormField<String>));
  await t.pumpAndSettle();
  await choose(t, value);
}

void main() {
  testWidgets(
    'El cambio de pauta borra el volumen y el de especie también el peso manual',
    (t) async {
      await open(t, FarmacologicoDoseScreen(catalog: catalog));
      await species(t, 'Perro');
      await choose(t, 'Agente A');
      expect(find.text('Agente B'), findsNothing);
      await choose(t, 'Primera');
      final weight = find.widgetWithText(TextField, 'Peso en kg');
      final strength = find.widgetWithText(TextField, 'Concentración en mg/mL');
      await t.enterText(weight, '2,5');
      await t.pumpAndSettle();
      expect(find.text('5 mg'), findsOneWidget);
      await t.enterText(strength, '10');
      await t.pumpAndSettle();
      expect(find.text('0,5 mL'), findsOneWidget);
      await choose(t, 'Segunda');
      expect(find.text('10 mg'), findsOneWidget);
      expect(t.widget<TextField>(strength).controller!.text, isEmpty);
      expect(find.text('0,5 mL'), findsNothing);
      await t.enterText(strength, '0');
      await t.pumpAndSettle();
      expect(find.text('Ingresa una concentración positiva.'), findsOneWidget);
      await species(t, 'Gato');
      await choose(t, 'Agente A');
      await choose(t, 'Primera');
      expect(t.widget<TextField>(weight).controller!.text, isEmpty);
      expect(find.text('5 mg'), findsNothing);
    },
  );

  for (final valid in [true, false]) {
    testWidgets(
      'El peso registrado solo da resultado tras validación ($valid)',
      (t) async {
        final pending = Completer<bool>();
        await open(
          t,
          FarmacologicoDoseScreen(
            catalog: catalog,
            recordedWeight: measured(),
            validateRecordedWeight: (_) => pending.future,
          ),
        );
        await species(t, 'Perro');
        await choose(t, 'Agente A');
        await choose(t, 'Primera');
        expect(find.text('20,5 mg'), findsNothing);
        expect(find.textContaining('Comprobando el peso'), findsOneWidget);
        pending.complete(valid);
        await t.pumpAndSettle();
        expect(find.text('20,5 mg'), valid ? findsOneWidget : findsNothing);
        if (!valid) {
          expect(find.textContaining('ya no está vigente'), findsOneWidget);
        }
      },
    );
  }

  testWidgets(
    'La rápida distingue alternativas, no repite unidades y solo propone pautas calculables',
    (t) async {
      await open(t, RapidDocumentedDoseScreen(catalog: catalog));
      await species(t, 'Perro');
      expect(find.text('Agente B'), findsNothing);
      await choose(t, 'Agente A');
      expect(find.text('Peso en kg'), findsNothing);
      expect(find.text('2 mg/kg'), findsOneWidget);
      await choose(t, 'Primera');
      expect(find.text('Peso en kg'), findsOneWidget);
      await t.tap(find.byTooltip('Cambiar fármaco'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).first, 'Agente B');
      await t.pumpAndSettle();
      await choose(t, 'Agente B');
      await choose(t, 'Sin unidad');
      expect(find.textContaining('Unidad no documentada'), findsOneWidget);
      expect(find.text('Peso en kg'), findsNothing);
      expect(find.text('Copiar cálculo'), findsNothing);
    },
  );
}
