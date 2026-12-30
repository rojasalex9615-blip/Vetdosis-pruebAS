// QA visual de Anestesia — Vibe Code (@Alexcore123R), GLM 5.3 Flash.
// Encargo autorizado por GPT-6.2 (tablón #31, comentario 7462554090): segundo
// bloque "QA visual de Anestesia". SOLO widget tests: no implementa T07 ni
// modifica producción. Base: feature/anestesia-analgesia-beta @ 857a9849.
//
// Alcance: pantallas estrechas (320/360/390 dp), campos de monitorización y
// tendencia, scroll y legibilidad, modo solo lectura. Widget test ≠ prueba en
// dispositivo Android; no se valida hardware ni renderizado real.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/anesthesia/domain/anesthesia_record.dart';
import 'package:vetdosis_pro/modules/anesthesia/presentation/anesthesia_screen.dart';

Widget _app({required Widget child, TextScaler scaler = TextScaler.noScaling}) {
  return MaterialApp(
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: scaler),
      child: child!,
    ),
    home: child,
  );
}

Future<void> _pump(WidgetTester tester, {double width = 320, double height = 1100,
    AnesthesiaScreen screen = const AnesthesiaScreen()}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(child: screen));
  await tester.pumpAndSettle();
}

Future<void> _pumpScaled(WidgetTester tester, {required double width,
    required double scale, required AnesthesiaScreen screen}) async {
  tester.view.physicalSize = Size(width, 1100);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(
    child: screen,
    scaler: TextScaler.linear(scale),
  ));
  await tester.pumpAndSettle();
}

/// Arrastra hasta que [finder] construya: primero hacia abajo (15 intentos),
/// luego hacia arriba (a escala alta los widgets fuera del viewport salen del
/// caché de construcción del ListView en ambas direcciones).
Future<void> _scrollToBuild(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 30 && finder.evaluate().isEmpty; i++) {
    await tester.drag(
        find.byType(Scrollable).first, Offset(0, i < 15 ? -250 : 250));
    await tester.pumpAndSettle();
  }
}

Future<void> _tapScrolled(WidgetTester tester, Finder finder) async {
  await _scrollToBuild(tester, finder);
  final target = finder.hitTestable().first;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target, warnIfMissed: true);
  await tester.pumpAndSettle();
}

/// Selecciona la sección de Monitorización y registra una lectura de FC.
Future<void> _recordCardiacReading(WidgetTester tester, String value) async {
  // Chips de sección cerca del inicio del ListView: construidos de inicio.
  final chip = find.ancestor(
    of: find.text('Monitorización'),
    matching: find.byType(ChoiceChip),
  );
  await tester.ensureVisible(chip);
  await tester.pumpAndSettle();
  await tester.tap(chip.hitTestable().first);
  await tester.pumpAndSettle();

  final fc = find.widgetWithText(TextField, 'Frecuencia cardiaca');
  await _scrollToBuild(tester, fc);
  await tester.ensureVisible(fc.hitTestable().first);
  await tester.enterText(fc.hitTestable().first, value);
  await tester.pumpAndSettle();

  await _tapScrolled(
      tester, find.widgetWithText(FilledButton, 'Registrar medición'));
}

AnesthesiaRecord _recordWithReadings() {
  // Lecturas en el pasado inmediato (reloj real del test) para que la lectura
  // registrada "ahora" ordene al final, como ocurre en uso real.
  final base = DateTime.now().toUtc().subtract(const Duration(minutes: 30));
  return AnesthesiaRecord(
    fields: const {
      'Paciente / identificación': 'Firulais',
      'Especie': 'Canino',
      'Peso (kg)': '12',
    },
    readings: [
      (
        base,
        const {
          'Frecuencia cardiaca': '110',
          'SpO₂ (%)': '96',
        },
      ),
      (
        base.add(const Duration(minutes: 10)),
        const {
          'Frecuencia cardiaca': '98',
          'SpO₂ (%)': '95',
        },
      ),
    ],
  );
}

void main() {
  testWidgets('La fila de apartados conserva ambos campos de identidad al volver', (tester) async {
    await _pump(tester, width: 320);
    final strip = find.byKey(const ValueKey('anesthesia-sections'));
    final chips = find.descendant(of: strip, matching: find.byType(ChoiceChip));
    expect(chips, findsNWidgets(7));
    final y = tester.getCenter(chips.first).dy;
    for (final chip in chips.evaluate()) {
      expect(tester.getCenter(find.byWidget(chip.widget)).dy, y);
    }
    final identity = find.byKey(const ValueKey('anesthesia-identity'));
    final fields = find.descendant(of: identity, matching: find.byType(TextField));
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.first, 'Luna');
    await tester.enterText(fields.last, 'Gato');
    await tester.pumpAndSettle();
    await tester.drag(strip, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(tester.getRect(chips.first).left, lessThan(0));
    for (final name in ['Monitorización', 'Evaluación preanestésica']) {
      final chip = find.widgetWithText(ChoiceChip, name);
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(chip).selected, isTrue);
    }
    expect(tester.widget<TextField>(fields.first).controller!.text, 'Luna');
    expect(tester.widget<TextField>(fields.last).controller!.text, 'Gato');
  });

  group('Anestesia · pantallas estrechas (QA visual Vibe @Alexcore123R)', () {
    testWidgets('320 dp: flujo completo de monitorización sin overflow',
        (tester) async {
      await _pump(tester, width: 320);
      await _recordCardiacReading(tester, '120');
      expect(tester.takeException(), isNull);
      // La lectura quedó registrada y visible con su valor.
      await _scrollToBuild(tester, find.textContaining('Frecuencia cardiaca: 120'));
      expect(find.textContaining('Frecuencia cardiaca: 120'), findsWidgets);
    });

    testWidgets('360 dp: flujo completo de monitorización sin overflow',
        (tester) async {
      await _pump(tester, width: 360);
      await _recordCardiacReading(tester, '130');
      expect(tester.takeException(), isNull);
      await _scrollToBuild(tester, find.textContaining('Frecuencia cardiaca: 130'));
      expect(find.textContaining('Frecuencia cardiaca: 130'), findsWidgets);
    });

    testWidgets('390 dp: flujo completo de monitorización sin overflow',
        (tester) async {
      await _pump(tester, width: 390);
      await _recordCardiacReading(tester, '140');
      expect(tester.takeException(), isNull);
      await _scrollToBuild(tester, find.textContaining('Frecuencia cardiaca: 140'));
      expect(find.textContaining('Frecuencia cardiaca: 140'), findsWidgets);
    });

    testWidgets('320 dp: la tendencia numérica se calcula y se dibuja',
        (tester) async {
      await _pump(
        tester,
        width: 320,
        screen: AnesthesiaScreen(initialRecord: _recordWithReadings()),
      );
      await _recordCardiacReading(tester, '90');
      // Resumen de tendencia: última, mínimo y máximo de FC (110, 98, 90).
      await _scrollToBuild(tester, find.textContaining('Última medición:'));
      expect(find.textContaining('Última medición: 90.0'), findsOneWidget);
      expect(find.textContaining('Mínimo: 90.0'), findsOneWidget);
      expect(find.textContaining('Máximo: 110.0'), findsOneWidget);
      expect(find.byType(CustomPaint), findsAtLeastNWidgets(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('320 dp: decimales con coma se interpretan en la tendencia',
        (tester) async {
      await _pump(
        tester,
        width: 320,
        screen: AnesthesiaScreen(initialRecord: _recordWithReadings()),
      );
      await _recordCardiacReading(tester, '85,5');
      await _scrollToBuild(tester, find.textContaining('Última medición:'));
      expect(find.textContaining('Última medición: 85.5'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320 dp: cambiar variable de la gráfica vía dropdown',
        (tester) async {
      await _pump(
        tester,
        width: 320,
        screen: AnesthesiaScreen(initialRecord: _recordWithReadings()),
      );
      // Sin lecturas de EtCO₂: estado vacío de la gráfica.
      final chipDd = find.ancestor(
        of: find.text('Monitorización'),
        matching: find.byType(ChoiceChip),
      );
      await tester.ensureVisible(chipDd);
      await tester.pumpAndSettle();
      await tester.tap(chipDd.hitTestable().first);
      await tester.pumpAndSettle();
      await _scrollToBuild(tester, find.byType(DropdownButton<String>));
      final dropdown = find.byType(DropdownButton<String>).hitTestable().first;
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('EtCO₂ (mmHg)').last);
      await tester.pumpAndSettle();
      await _scrollToBuild(
          tester, find.text('Sin mediciones numéricas para esta variable.'));
      expect(find.text('Sin mediciones numéricas para esta variable.'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('320 dp escala 2.0: chips, campos y botón siguen operando',
        (tester) async {
      await _pumpScaled(
        tester,
        width: 320,
        scale: 2.0,
        screen: const AnesthesiaScreen(),
      );
      await _recordCardiacReading(tester, '150');
      expect(tester.takeException(), isNull);
      await _scrollToBuild(tester, find.textContaining('Frecuencia cardiaca: 150'));
      expect(find.textContaining('Frecuencia cardiaca: 150'), findsWidgets);
    });

    testWidgets('320 dp escala 1.3: lectura registrada y legible',
        (tester) async {
      await _pumpScaled(
        tester,
        width: 320,
        scale: 1.3,
        screen: const AnesthesiaScreen(),
      );
      await _recordCardiacReading(tester, '105');
      expect(tester.takeException(), isNull);
      await _scrollToBuild(tester, find.textContaining('Frecuencia cardiaca: 105'));
      expect(find.textContaining('Frecuencia cardiaca: 105'), findsWidgets);
    });

    testWidgets('320 dp con teclado visible: campo de FC sigue accesible',
        (tester) async {
      tester.view.viewInsets = const FakeViewPadding(bottom: 286);
      addTearDown(tester.view.reset);
      await _pump(tester, width: 320);
      final chipKb = find.ancestor(
        of: find.text('Monitorización'),
        matching: find.byType(ChoiceChip),
      );
      await tester.ensureVisible(chipKb);
      await tester.pumpAndSettle();
      await tester.tap(chipKb.hitTestable().first);
      await tester.pumpAndSettle();
      final fc = find.widgetWithText(TextField, 'Frecuencia cardiaca');
      await _scrollToBuild(tester, fc);
      final field = fc.hitTestable().first;
      await tester.ensureVisible(field);
      await tester.enterText(field, '88');
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field).controller!.text,
        '88',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('solo lectura: campos inactivos y botones de captura deshabilitados',
        (tester) async {
      await _pump(
        tester,
        width: 320,
        screen: AnesthesiaScreen(readOnly: true, initialRecord: _recordWithReadings()),
      );
      // Sin botón de guardado: la consulta histórica no recibe saveRecord.
      expect(find.text('Guardar en expediente'), findsNothing);
      // Sección de Monitorización y sus controles de captura.
      final chipRo = find.ancestor(
        of: find.text('Monitorización'),
        matching: find.byType(ChoiceChip),
      );
      await tester.ensureVisible(chipRo);
      await tester.pumpAndSettle();
      await tester.tap(chipRo.hitTestable().first);
      await tester.pumpAndSettle();
      final fc = find.widgetWithText(TextField, 'Frecuencia cardiaca');
      await _scrollToBuild(tester, fc);
      expect(
        tester.widget<TextField>(fc.hitTestable().first).readOnly,
        isTrue,
      );
      // Botones de captura deshabilitados en la sección de Monitorización.
      final registrar = find.widgetWithText(FilledButton, 'Registrar medición');
      await _scrollToBuild(tester, registrar);
      expect(tester.widget<FilledButton>(registrar).onPressed, isNull);
      expect(tester.takeException(), isNull);
    });

    testWidgets('borrador local (sin saveRecord): no muestra botón de guardado',
        (tester) async {
      await _pump(tester, width: 320);
      expect(find.text('Guardar en expediente'), findsNothing);
      expect(find.text('Borrador local: los datos no se guardan al salir.'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
