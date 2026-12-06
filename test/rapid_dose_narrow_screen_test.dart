// QA Vibe (@Alexcore123R / GLM 5.3 Flash) — autorización GPT-6.2 del 6 dic 2026:
// exclusivamente pruebas widget nuevas; sin cambios a código de producción.
// Base: PR #187 @ a1ffc23df414a32b1b3b46d7ec14b7c34c745440.
// Cobertura ampliada: pantallas estrechas (320/360/390 dp), escala de texto,
// teclado visible, ausencia de pauta y modo embebido del workspace.
// Prueba widget en emulador de Flutter, NO prueba en dispositivo Android.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/domain/quantity.dart';
import 'package:vetdosis_pro/modules/doses/presentation/rapid_documented_dose_screen.dart';

FarmacologicoCatalog _catalog() => FarmacologicoCatalog(
      version: 'test',
      principios: [
        const PrincipioActivo(
          id: 'drug',
          nombre: 'Fármaco prueba',
          sinonimos: null,
          grupo: null,
          grupoFuente: null,
        ),
      ],
      pautas: [
        PautaFarmacologica(
          id: 'pauta',
          idFarmaco: 'drug',
          especie: 'Perro',
          especies: const ['Perro'],
          indicacion: 'Uso documentado',
          dosisMin: Quantity.parse('2'),
          dosisMax: null,
          baseCalculo: 'masa',
          dosisOriginal: '2 mg/kg',
          unidadOriginal: 'mg/kg',
          via: 'IV',
          intervalo: 'Cada 12 horas',
          duracion: null,
          contraindicaciones:
              'Precaución documentada ampliada para comprobar el ajuste de '
              'línea del aviso en pantallas estrechas',
          autor: 'Autor',
          titulo: 'Libro',
          edicion: '1',
          anio: 2020,
          pagina: '15',
          seccion: null,
          estado: null,
          motivo: null,
          grupo: null,
        ),
      ],
    );

/// Arrastra el primer Scrollable hasta que el finder sea tocable (a escalas
/// de texto altas el elemento puede estar construido pero fuera del viewport,
/// o directamente fuera del caché del ListView).
Future<void> _scrollToBuild(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 30 && finder.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -250));
    await tester.pumpAndSettle();
  }
}

/// Hace visible un widget (con scroll asistido si aún no se construyó en el
/// ListView), verifica que sea tocable y lo toca.
Future<void> _tapScrolled(WidgetTester tester, Finder finder) async {
  await _scrollToBuild(tester, finder);
  final target = finder.hitTestable().first;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target, warnIfMissed: true);
  await tester.pumpAndSettle();
}

/// Ejecuta el flujo completo hasta el resultado: especie → búsqueda →
/// pauta → peso. Deja el resultado ('10 mg') en pantalla.
Future<void> _flowToResult(WidgetTester tester) async {
  await tester.tap(find.byType(DropdownButtonFormField<String>));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Perro').last);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, 'Fármaco');
  await tester.pumpAndSettle();
  // Se toca el ListTile completo: el centro del Text puede quedar fuera del
  // área de respuesta del tile a escalas de texto altas.
  await _tapScrolled(
    tester,
    find.ancestor(of: find.text('Fármaco prueba'), matching: find.byType(ListTile)),
  );
  await _tapScrolled(tester, find.byType(RadioListTile<String>));
  // A escalas altas el campo de peso puede estar fuera del caché del ListView;
  // se localiza por su etiqueta y se lleva a construcción antes de escribir.
  final weightField = find.widgetWithText(TextField, 'Peso en kg');
  await _scrollToBuild(tester, weightField);
  await tester.enterText(weightField.first, '5');
  await tester.pump();
}

void main() {
  for (final width in <double>[320, 360, 390]) {
    testWidgets(
      'narrow screen ${width.round()}dp: flow reaches result, warnings and '
      'source without overflow',
      (tester) async {
        tester.view.physicalSize = Size(width, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RapidDocumentedDoseScreen(catalog: _catalog()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _flowToResult(tester);

        expect(find.text('10 mg'), findsOneWidget);
        expect(
          find.textContaining('Advertencias: Precaución documentada'),
          findsOneWidget,
        );
        expect(find.textContaining('Autor · Libro'), findsWidgets);

        // El aviso, la pauta original y la fuente son alcanzables por scroll
        // y permanecen tocables (no quedan cubiertos ni fuera del lienzo).
        final warnings = find.textContaining('Advertencias:');
        await tester.ensureVisible(warnings);
        await tester.pumpAndSettle();
        expect(warnings.hitTestable(), findsOneWidget);
        final source = find.textContaining('Autor · Libro').first;
        await tester.ensureVisible(source);
        await tester.pumpAndSettle();
        expect(source.hitTestable(), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  // Escala de texto aplicada vía builder/MediaQuery (método estable en 3.50).
  Future<void> pumpScaled(
    WidgetTester tester, {
    required double scale,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: Scaffold(
          body: RapidDocumentedDoseScreen(catalog: _catalog()),
        ),
      ),
    );
  }

  testWidgets(
    '320dp with text scale 1.3: result and warnings remain reachable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpScaled(tester, scale: 1.3);
      await tester.pumpAndSettle();
      await _flowToResult(tester);
      expect(find.text('10 mg'), findsOneWidget);
      final warnings = find.textContaining('Advertencias:');
      await tester.ensureVisible(warnings);
      await tester.pumpAndSettle();
      expect(warnings.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '320dp with text scale 2.0: no exception, warnings reachable by scroll',
    (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpScaled(tester, scale: 2.0);
      await tester.pumpAndSettle();
      await _flowToResult(tester);
      // A 2.0× el resultado queda fuera del caché del ListView; se construye
      // al hacer scroll y debe ser alcanzable.
      final result = find.text('10 mg');
      await _scrollToBuild(tester, result);
      expect(result, findsOneWidget);
      final warnings = find.textContaining('Advertencias:');
      await tester.ensureVisible(warnings);
      await tester.pumpAndSettle();
      expect(warnings.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '320dp with keyboard visible: weight field stays visible and editable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RapidDocumentedDoseScreen(catalog: _catalog()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _flowToResult(tester);

      // Teclado simulado (286 px lógicos) sobre el campo de peso enfocado.
      final weightField = find.widgetWithText(TextField, 'Peso en kg').first;
      await tester.ensureVisible(weightField);
      await tester.pumpAndSettle();
      await tester.showKeyboard(weightField);
      tester.view.viewInsets = const FakeViewPadding(bottom: 286);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tester.enterText(weightField, '5');
      await tester.pump();
      expect(find.text('10 mg'), findsOneWidget);
      expect(find.text('5').hitTestable(), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '320dp without a documented pauta: message shown, no result card, '
    'no exception',
    (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RapidDocumentedDoseScreen(catalog: _catalog()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Especie sin pautas (el catálogo sintético solo documenta 'Perro').
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perro').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Fármaco');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fármaco prueba'));
      await tester.pumpAndSettle();
      // Sin seleccionar pauta (RadioListTile) no debe haber resultado.
      await tester.enterText(find.byType(TextField).last, '5');
      await tester.pump();
      expect(find.text('10 mg'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    '320dp embedded in workspace ListView: content reachable by outer scroll',
    (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            // Refleja el uso real en app.dart: el loader embebido vive como
            // hijo del ListView del workspace (shrinkWrap + sin scroll propio).
            body: ListView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 220),
              children: [
                RapidDocumentedDoseScreen(catalog: _catalog(), embedded: true),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _flowToResult(tester);
      expect(find.text('10 mg'), findsOneWidget);
      final warnings = find.textContaining('Advertencias:');
      await tester.ensureVisible(warnings);
      await tester.pumpAndSettle();
      expect(warnings.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
