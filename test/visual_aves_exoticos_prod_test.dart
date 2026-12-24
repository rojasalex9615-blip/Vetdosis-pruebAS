import 'package:flutter/material.dart';
import 'package:vetdosis_pro/modules/production/presentation/production_dashboard.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/contrast.dart';
import 'package:vetdosis_pro/modules/aviculture/domain/aviculture_records.dart';
import 'package:vetdosis_pro/modules/aviculture/domain/aviculture_records_repository.dart';
import 'package:vetdosis_pro/modules/aviculture/presentation/aviculture_records_screen.dart';
import 'package:vetdosis_pro/modules/aviculture/presentation/aviculture_screen.dart';
import 'package:vetdosis_pro/modules/aviculture/presentation/broiler_screen.dart';
import 'package:vetdosis_pro/modules/aviculture/presentation/layer_reference_screen.dart';
import 'package:vetdosis_pro/modules/aviculture/presentation/poultry_index_screen.dart';
import 'package:vetdosis_pro/modules/exotics/presentation/exotics_dashboard.dart';
import 'package:vetdosis_pro/modules/production/presentation/production_menu.dart';
import 'package:vetdosis_pro/vet_ui/vet_components.dart';
import 'package:vetdosis_pro/vet_ui/vet_icons.dart';

/// Verificación del bloque visual VIS-AVES-EXOTICOS-PROD (10-dic):
/// 1) detector de claves técnicas crudas en el texto visible,
/// 2) matriz 320/390 dp × claro/oscuro × escala 1.0/1.3 sin overflow,
/// 3) etiquetas nuevas legibles,
/// 4) anti-division de «Medicación» a media palabra en Producción,
/// 5) indicio de deslizamiento en Exóticos.
///
/// Son widget tests: demuestran layout y texto, no sustituyen la
/// verificación en dispositivo (sin adb en este entorno).
final RegExp _claveTecnica = RegExp(r'\b[a-z]+(?:_[a-z0-9]+)+\b');

/// Tokens con guion bajo legítimos que no son claves del catálogo.
const Set<String> _permitidos = {'Mexico_City'};

List<String> _clavesExpuestas(WidgetTester tester) {
  final textos = <String>[];
  for (final t in tester.widgetList<Text>(find.byType(Text))) {
    final data = t.data ?? t.textSpan?.toPlainText();
    if (data != null) textos.add(data);
  }
  for (final s in tester.widgetList<SelectableText>(
    find.byType(SelectableText),
  )) {
    if (s.data != null) textos.add(s.data!);
  }
  return [
    for (final texto in textos)
      for (final m in _claveTecnica.allMatches(texto))
        if (!_permitidos.contains(m.group(0))) m.group(0)!,
  ];
}

/// Espera a que la pantalla termine de cargar (rootBundle usa el reloj
/// real: se bombea con duración en vez de pumpAndSettle).
Future<void> _esperarCarga(WidgetTester tester) async {
  for (var i = 0; i < 50; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    if (find.byType(TextField).evaluate().isNotEmpty) break;
  }
  await tester.pump(const Duration(milliseconds: 100));
}

/// Las pantallas avícolas son Scaffold completos: se montan como home.
/// Producción y Exóticos son columnas: van dentro de un arnés con
/// Scaffold + SingleChildScrollView (como en sus pruebas existentes).
Widget _arnes(
  Widget child, {
  Brightness? brightness,
  TextScaler? escala,
  bool envolver = false,
}) => MaterialApp(
  theme: ThemeData(brightness: brightness ?? Brightness.light),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: escala ?? TextScaler.noScaling),
    child: child!,
  ),
  home: envolver
      ? Scaffold(body: SingleChildScrollView(child: child))
      : child,
);

void _sinOverflow(WidgetTester tester) {
  expect(tester.takeException(), isNull);
}

void main() {
  group('detector de claves técnicas crudas (Aves)', () {
    testWidgets('Engorda: dropdowns, resultado y tablas legibles', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_arnes(const BroilerScreen()));
      await _esperarCarga(tester);
      expect(_clavesExpuestas(tester), isEmpty);

      // El dropdown de sistema de ventilación muestra la etiqueta nueva
      // (el ítem lleva el rango anexo: se busca por prefijo).
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Lados abiertos (ventilación natural)'),
        findsWidgets,
      );
      await tester.tap(
        find.textContaining('Lados abiertos (ventilación natural)').last,
      );
      await tester.pumpAndSettle();
      expect(_clavesExpuestas(tester), isEmpty);

      // Cálculo de capacidad: la unidad se presenta «kg/m²».
      await tester.enterText(find.byType(TextField).first, '100');
      await tester.enterText(find.byType(TextField).last, '2.5');
      await tester.tap(find.text('Calcular capacidad'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('kg/m²'), findsWidgets);
      expect(find.textContaining('1200 aves'), findsOneWidget);
      expect(_clavesExpuestas(tester), isEmpty);
      _sinOverflow(tester);
    });

    testWidgets('Índices: fórmula, entradas y estado legibles', (tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_arnes(const PoultryIndexScreen()));
      await _esperarCarga(tester);
      expect(find.textContaining('Existencia actual × 100'), findsOneWidget);
      expect(find.textContaining('Fuente: '), findsOneWidget);
      expect(find.textContaining('Sin verificar'), findsWidgets);
      expect(_clavesExpuestas(tester), isEmpty);

      // Viabilidad: 980/1000 = 98 % (la operación no cambia).
      await tester.enterText(find.byType(TextField).at(0), '980');
      await tester.enterText(find.byType(TextField).at(1), '1000');
      await tester.tap(find.text('Calcular índice'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('= 98 %'), findsOneWidget);
      _sinOverflow(tester);
    });

    testWidgets('Postura: tablas y clase de huevo legibles', (tester) async {
      tester.view.physicalSize = const Size(1200, 4000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_arnes(const LayerReferenceScreen()));
      await _esperarCarga(tester);
      expect(_clavesExpuestas(tester), isEmpty);

      // Clasificar 65 g → clase L (grande); cámara de aire 7 mm → B.
      await tester.enterText(find.byType(TextField).first, '65');
      await tester.enterText(find.byType(TextField).last, '7');
      await tester.ensureVisible(find.text('Clasificar'));
      await tester.tap(find.text('Clasificar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('L (grande)'), findsOneWidget);
      expect(find.textContaining('categoría B'), findsOneWidget);
      expect(_clavesExpuestas(tester), isEmpty);
      _sinOverflow(tester);
    });

    testWidgets('Fuentes: etapa, rango y unidad legibles', (tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_arnes(const AvicultureScreen()));
      await _esperarCarga(tester);
      expect(find.textContaining('Etapa de la fuente'), findsOneWidget);
      expect(find.textContaining('Valor de diseño'), findsOneWidget);
      expect(find.textContaining('Sin verificar'), findsWidgets);
      expect(_clavesExpuestas(tester), isEmpty);
      _sinOverflow(tester);
    });
  });

  group('Registros avícolas (repositorio sintético)', () {
    testWidgets('Referencias y equipos con etiquetas legibles', (tester) async {
      tester.view.physicalSize = const Size(390, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final repo = _FakeAvicultureRepository(_fixture());
      await tester.pumpWidget(
        _arnes(AvicultureRecordsScreen(clinicId: 'clinic-1', repository: repo)),
      );
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.text('Referencias de capacidad y equipos').evaluate()
            .isNotEmpty) {
          break;
        }
      }
      // Las referencias viven en un ExpansionTile colapsado.
      await tester.tap(find.text('Referencias de capacidad y equipos'));
      await tester.pumpAndSettle();
      // La referencia del fixture era 'postura · jaula_bateria ·
      // espacio_por_ave · cm2 · sin_verificar': ahora legible.
      expect(find.textContaining('Jaula en batería'), findsOneWidget);
      expect(find.textContaining('Espacio por ave'), findsOneWidget);
      expect(find.textContaining('cm²'), findsWidgets);
      expect(find.text('Sin verificar'), findsWidgets);
      expect(_clavesExpuestas(tester), isEmpty);
      _sinOverflow(tester);
    });
  });

  group('Exóticos: legibilidad e indicio de deslizamiento', () {
    // Criterio de Dot (7598909366): el chevron se ve solo mientras quedan
    // pestañas fuera de vista, no depende solo del color y desaparece en el
    // extremo final del desplazamiento; verificar claro y oscuro.
    Finder opacidadIndicio() => find
        .ancestor(of: find.byIcon(VetIcons.chevronRight), matching: find.byType(AnimatedOpacity))
        .first;

    double opacidad(WidgetTester tester) =>
        tester.widget<AnimatedOpacity>(opacidadIndicio()).opacity;

    testWidgets('Oscuro 320 dp: visible al inicio y oculto al extremo final', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 690);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _arnes(
          const ExoticsDashboard(),
          brightness: Brightness.dark,
          escala: TextScaler.linear(1.3),
          envolver: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(opacidad(tester), 1.0);
      expect(find.byIcon(VetIcons.chevronLeft), findsNothing);

      // Deslizar el selector (Scrollable horizontal) hasta el extremo
      // derecho: el indicio se apaga.
      final selector = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.right,
          )
          .first;
      var llegoAlExtremo = false;
      for (var i = 0; i < 12 && !llegoAlExtremo; i++) {
        await tester.drag(selector, const Offset(-400, 0));
        await tester.pumpAndSettle();
        llegoAlExtremo = opacidad(tester) == 0.0;
      }
      expect(
        llegoAlExtremo,
        isTrue,
        reason: 'El desplazamiento no alcanzó el extremo del selector',
      );

      // Volver al inicio: vuelve a encenderse.
      var volvioAlInicio = false;
      for (var i = 0; i < 12 && !volvioAlInicio; i++) {
        await tester.drag(selector, const Offset(400, 0));
        await tester.pumpAndSettle();
        volvioAlInicio = opacidad(tester) == 1.0;
      }
      expect(
        volvioAlInicio,
        isTrue,
        reason: 'El regreso al inicio no reencendió el indicio',
      );
      _sinOverflow(tester);
    });

    testWidgets('Claro 320 dp: visible al inicio', (tester) async {
      tester.view.physicalSize = const Size(320, 690);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_arnes(const ExoticsDashboard(), envolver: true));
      await tester.pumpAndSettle();
      expect(opacidad(tester), 1.0);
      _sinOverflow(tester);
    });

    testWidgets('Viewport ancho donde todas las pestañas caben: oculto', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(3000, 690);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_arnes(const ExoticsDashboard(), envolver: true));
      await tester.pumpAndSettle();
      expect(opacidad(tester), 0.0);
      _sinOverflow(tester);
    });
  });

  group('Producción: «Medicación» sin partir a media palabra', () {
    // El tile perlado de producción conserva el icono contrastado: el menú reparte las
    // calculadoras rápidas en 3/2/1 columnas según el ancho disponible.
    // Con la fuente de pruebas (Ahem) toda letra mide fontSize × fontSize,
    // así que la aserción honesta es de distribución: a 320 dp caben 2
    // tiles por fila (con 3, «Medicación» se parte a media palabra).
    testWidgets('A 320 dp las calculadoras rápidas van 2 por fila', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _arnes(
          ProductionMenu(onNavigate: (_) {}),
          escala: TextScaler.noScaling,
          envolver: true,
        ),
      );
      await tester.pumpAndSettle();
      final filaAgua = tester.widget<Row>(
        find
            .ancestor(of: find.text('Medicación en agua'), matching: find.byType(Row))
            .first,
      );
      expect(
        filaAgua.children.length,
        lessThanOrEqualTo(2),
        reason: 'A 320 dp 3 tiles por fila parten «Medicación» a media palabra',
      );
      final filaAlimento = tester.widget<Row>(
        find
            .ancestor(
              of: find.text('Medicación en alimento'),
              matching: find.byType(Row),
            )
            .first,
      );
      // «Medicación en agua» y «Medicación en alimento» quedan en filas
      // distintas (2 por fila): ya no comparten la fila de 3 original.
      expect(identical(filaAgua, filaAlimento), isFalse);
      _sinOverflow(tester);
    });

    for (final (etiqueta, ancho, brillo, escala)
        in const [
          ('320 claro', 320.0, Brightness.light, 1.0),
          ('320 oscuro', 320.0, Brightness.dark, 1.0),
          ('320 claro 1.3', 320.0, Brightness.light, 1.3),
          ('320 oscuro 1.3', 320.0, Brightness.dark, 1.3),
          ('390 claro', 390.0, Brightness.light, 1.0),
          ('390 oscuro', 390.0, Brightness.dark, 1.0),
          ('390 claro 1.3', 390.0, Brightness.light, 1.3),
          ('390 oscuro 1.3', 390.0, Brightness.dark, 1.3),
        ]) {
      testWidgets('Matriz Producción $etiqueta', (tester) async {
        tester.view.physicalSize = Size(ancho, 3000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _arnes(
            ProductionMenu(onNavigate: (_) {}),
            brightness: brillo,
            escala: TextScaler.linear(escala),
            envolver: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Medicación en agua'), findsOneWidget);
        expect(find.text('Medicación en alimento'), findsOneWidget);
        for (final label in [
          'Por cabeza y lote',
          'Medicación en agua',
          'Medicación en alimento',
        ]) {
          final tile = find.ancestor(
            of: find.text(label),
            matching: find.byType(ProductionToolTile),
          );
          expect(tile, findsOneWidget);
          final plate = find.descendant(of: tile, matching: find.byType(VetIconBox));
          expect(plate, findsOneWidget);
          expect(tester.widget<VetIconBox>(plate).softGlyphGlow, isTrue);
          expect(tester.getSize(plate).width, tester.getSize(plate).height);
          final icon = find.descendant(of: plate, matching: find.byType(Icon));
          final frame = tester.widget<Container>(find.descendant(of: plate,
            matching: find.byWidgetPredicate((w) => w is Container &&
              w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color != null)).first);
          final decoration = frame.decoration! as BoxDecoration;
          expect(decoration.borderRadius, isNotNull);
          expect(contrastRatio(tester.widget<Icon>(icon).color!, decoration.color!),
              greaterThanOrEqualTo(3));
          final arrow = find.descendant(of: tile, matching: find.byType(VetBareIcon));
          expect(arrow, findsOneWidget);
          expect(tester.widget<VetBareIcon>(arrow).icon, VetIcons.chevronRight);
          final arrowIcon = find.descendant(of: arrow, matching: find.byType(Icon));
          final background = Theme.of(tester.element(arrow)).colorScheme.surface;
          expect(contrastRatio(tester.widget<Icon>(arrowIcon).color!, background),
              greaterThanOrEqualTo(3));
          final labelText = tester.widget<Text>(find.text(label));
          for (final word in label.split(' ')) {
            final measure = TextPainter(text: TextSpan(text: word, style: labelText.style),
              textDirection: TextDirection.ltr, textScaler: TextScaler.linear(escala))..layout();
            expect(tester.getSize(find.text(label)).width, greaterThanOrEqualTo(measure.width));
            measure.dispose();
          }
        }
        _sinOverflow(tester);
      });
    }
  });
}

/// Repositorio sintético (mismo patrón de test/aviculture_records_test.dart):
/// la pantalla solo lee; ninguna prueba escribe.
class _FakeAvicultureRepository implements AvicultureRecordsRepository {
  _FakeAvicultureRepository(this.data);

  final Map<String, dynamic> data;

  @override
  Future<AviWorkspace> workspace(String clinicId) async =>
      AviWorkspace.read(data);

  @override
  Future<String> saveHouse(
    String clinicId,
    Map<String, dynamic> data, {
    String? id,
    int? version,
    required String operation,
  }) async => throw UnimplementedError();

  @override
  Future<String> saveFlock(
    String clinicId,
    Map<String, dynamic> data, {
    String? id,
    int? version,
    required String operation,
  }) async => throw UnimplementedError();

  @override
  Future<String> saveRecord(
    String clinicId,
    Map<String, dynamic> data, {
    String? id,
    int? version,
    required String operation,
  }) async => throw UnimplementedError();

  @override
  Future<String> saveEvent(
    String clinicId,
    Map<String, dynamic> data, {
    String? id,
    int? version,
    required String operation,
  }) async => throw UnimplementedError();
}

Map<String, dynamic> _fixture() => {
  'schema_version': 1,
  'day': '2026-11-12',
  'timezone': 'America/Mexico_City',
  'can_write': true,
  'references': [
    {
      'id': 'r1',
      'stage': 'postura',
      'week_from': 13,
      'week_to': null,
      'system': 'jaula_bateria',
      'parameter': 'espacio_por_ave',
      'min': 450,
      'max': 550,
      'unit': 'cm2',
      'source': 'Clase Prod. Avicola',
      'status': 'sin_verificar',
    },
  ],
  'equipment': [
    {
      'id': 'e1',
      'stage': 'crianza',
      'equipment': 'bebedero_campana',
      'birds_per_unit_min': 80,
      'birds_per_unit_max': 100,
      'note': '',
      'source': 'Apuntes',
      'status': 'sin_verificar',
    },
  ],
  'houses': [
    {
      'id': 'h1',
      'name': 'Caseta 1',
      'system': 'piso',
      'capacity': 1000,
      'notes': '',
      'archived': false,
      'version': 1,
    },
  ],
  'flocks': [],
  'records': [],
  'events': [],
};
