import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/data/catalog_repository.dart';
import 'package:vetdosis_pro/modules/doses/domain/catalog.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_review_gate.dart';
import 'package:vetdosis_pro/modules/doses/domain/tabla_dosis.dart';
import 'package:vetdosis_pro/modules/doses/presentation/tabla_dosis_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/vademecum_screen.dart';

const _farmacologico = '''
{"schema_version":1,"version":"prueba","farmacos":[
  {"id":"F1","principio_activo":"Fenbendazol","grupo_clasificacion":"II"}],
 "dosis":[
  {"id":"D1","id_farmaco":"F1","especie":"Perro y gato","especies":["Perro","Gato"],
   "indicacion":"Parásitos","dosis_original":"50","unidad_original":"mg/kg",
   "dosis_min":"50","dosis_max":"50","base_calculo":"masa","via":"oral"},
  {"id":"D2","id_farmaco":"F1","especie":"Bovino","especies":["Bovino"],
   "indicacion":"Neumonía","dosis_min":"5","dosis_max":"10",
   "base_calculo":"masa","via":"i.m."}]}
''';

const _marcas = '''
{"schema_version":1,"note":"","pautas":[
  {"id":"m1","product_name":"PANACUR 10%","manufacturer":"LAB A",
   "product_url":"https://example.test/m1",
   "presentation":"Suspensión oral; frasco de 100 mL",
   "ingredients":"Fenbendazol","species":"Caninos",
   "literal":"1 mL por 2 kg cada 24 h durante 3 días",
   "route":"Oral","dose_amount":"1","dose_unit":"mL",
   "dose_reference":"por 2 kg","rule":"proporcional al peso",
   "interval":"cada 24 horas","duration":"3 días","state":"sin verificar",
   "warnings":[]},
  {"id":"m2","product_name":"BOVIMAX","manufacturer":"LAB B",
   "product_url":"https://example.test/m2","ingredients":"Oxitetraciclina",
   "species":"Bovinos","literal":"5 mg/kg","route":"i.m.",
   "dose_amount":"5","dose_unit":"mg","dose_reference":"por 1 kg",
   "rule":"proporcional al peso","state":"sin verificar","warnings":[]}]}
''';

class _EmptyCatalog implements CatalogRepository {
  @override
  Future<DoseCatalog> load() async => DoseCatalog.parse(
    '{"schema_version":1,"catalog_version":"0.1.0",'
    '"estado":"sin verificar","fuentes":[],"farmacos":[]}',
  );
}

FilaDosis _fila(
  int i, {
  OrigenDosis origen = OrigenDosis.principio,
  String especie = 'Perros',
  List<String>? grupos,
  String? indicacion,
  List<String>? advertencias,
}) {
  final marca = origen == OrigenDosis.marca;
  return FilaDosis(
    id: 'F$i',
    origen: origen,
    especie: especie,
    grupos: grupos ?? const ['Perros'],
    principioActivo: 'Agente $i',
    nombreComercial: marca ? 'MARCA $i' : '—',
    presentacion: '—',
    indicacion: indicacion ?? 'Indicación $i',
    dosis: '${i + 1} mg/kg',
    via: 'Oral',
    intervalo: 'cada 24 h',
    duracion: '3 días',
    condiciones: '—',
    edadPeso: '—',
    fuente: 'Fuente $i',
    advertencias: advertencias ?? const <String>[],
    anio: '2026',
    estado: 'sin verificar',
  );
}

TablaDosis _tabla(List<FilaDosis> filas) => TablaDosis(
  filas: filas,
  version: 'prueba',
  nota: 'Tabla de prueba sin validación clínica.',
);

TablaDosis _tablaConOrigenes(int cuantas) => _tabla([
  for (var i = 0; i < cuantas; i++)
    _fila(i, origen: i.isEven ? OrigenDosis.principio : OrigenDosis.marca),
]);

Future<void> _pump(WidgetTester tester, Widget child) async {
  await tester.binding.setSurfaceSize(const Size(800, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
  await tester.pumpAndSettle();
}

SliverChildBuilderDelegate _delegado(WidgetTester tester) =>
    tester.widget<SliverList>(find.byType(SliverList, skipOffstage: false)).delegate
        as SliverChildBuilderDelegate;

void main() {
  testWidgets('muestra todas las filas sin límite artificial de 200', (
    tester,
  ) async {
    await _pump(tester, TablaDosisScreen(tabla: _tablaConOrigenes(250)));

    expect(find.textContaining('250 filas'), findsWidgets);
    expect(
      _delegado(tester).childCount,
      250,
      reason: 'la lista virtualizada no debe recortar el catálogo',
    );
  });

  testWidgets('busca en las 15 columnas y no inventa coincidencias', (
    tester,
  ) async {
    await _pump(tester, TablaDosisScreen(tabla: _tablaConOrigenes(5)));

    await tester.enterText(find.byType(TextField), 'Agente 3');
    await tester.pumpAndSettle();
    expect(_delegado(tester).childCount, 1);
    expect(find.text('Agente 3'), findsOneWidget);
    expect(find.text('Agente 2'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(_delegado(tester).childCount, 0);
    expect(find.text('Ninguna fila coincide con la búsqueda.'), findsOneWidget);
  });

  testWidgets('filtra por origen con los chips sin mezclar fuentes', (
    tester,
  ) async {
    await _pump(tester, TablaDosisScreen(tabla: _tablaConOrigenes(5)));

    await tester.tap(find.widgetWithText(ChoiceChip, 'Marca comercial'));
    await tester.pumpAndSettle();
    expect(_delegado(tester).childCount, 2);
    expect(find.text('MARCA 1'), findsOneWidget);
    expect(find.text('Agente 0'), findsNothing);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Principio activo'));
    await tester.pumpAndSettle();
    expect(_delegado(tester).childCount, 3);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Todo'));
    await tester.pumpAndSettle();
    expect(_delegado(tester).childCount, 5);
  });

  testWidgets('filtra por especie desde el desplegable', (tester) async {
    final tabla = _tabla([
      _fila(0),
      _fila(1),
      _fila(2),
      _fila(3, especie: 'Bovino', grupos: const ['Bovinos']),
      _fila(4, especie: 'Bovino', grupos: const ['Bovinos']),
    ]);
    await _pump(tester, TablaDosisScreen(tabla: tabla));

    await tester.tap(find.text('Todas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bovinos').last);
    await tester.pumpAndSettle();

    expect(_delegado(tester).childCount, 2);
    expect(find.text('Agente 4'), findsOneWidget);
    expect(find.text('Agente 0'), findsNothing);
  });

  testWidgets('exporta solo lo filtrado con encabezado de 15 columnas', (
    tester,
  ) async {
    String? nombre;
    String? contenido;
    await _pump(
      tester,
      TablaDosisScreen(
        tabla: _tablaConOrigenes(5),
        compartir: (n, c) async {
          nombre = n;
          contenido = c;
        },
      ),
    );

    await tester.enterText(find.byType(TextField), 'MARCA 1');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Exportar'));
    await tester.pumpAndSettle();

    expect(nombre, 'tabla-dosis-1-filas.csv');
    expect(contenido, isNotNull);
    expect(contenido!.startsWith('\uFEFF'), isTrue);
    final lineas = contenido!.substring(1).split('\r\n')..removeLast();
    expect(lineas.first, columnasTablaDosis.join(','));
    expect(lineas.length, 2);
    expect(lineas.last, contains('MARCA 1'));
  });

  testWidgets('el CSV neutraliza fórmulas en cualquier celda', (tester) async {
    String? contenido;
    await _pump(
      tester,
      TablaDosisScreen(
        tabla: _tabla([_fila(0, indicacion: '=1+1')]),
        compartir: (_, c) async => contenido = c,
      ),
    );

    await tester.tap(find.textContaining('Exportar'));
    await tester.pumpAndSettle();

    expect(contenido, contains("'=1+1"));
  });

  testWidgets('sin coincidencias la exportación queda desactivada', (
    tester,
  ) async {
    await _pump(tester, TablaDosisScreen(tabla: _tablaConOrigenes(3)));

    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();

    expect(find.text('Sin filas para exportar'), findsOneWidget);
    final boton = tester.widget<Widget>(
      find.byWidgetPredicate((w) => w is FilledButton),
    ) as FilledButton;
    expect(boton.onPressed, isNull);
  });

  testWidgets('el vademécum abre la tabla con los catálogos en memoria', (
    tester,
  ) async {
    await _pump(
      tester,
      SingleChildScrollView(
        child: VademecumScreen(
          catalog: _EmptyCatalog(),
          pautas: ManufacturerPautaCatalog.parse(_marcas),
          farmacologico: FarmacologicoCatalog.parse(_farmacologico),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Tabla acumulativa'));
    await tester.tap(find.text('Tabla acumulativa'));
    await tester.pumpAndSettle();

    expect(find.text('Tabla acumulativa de dosis'), findsOneWidget);
    expect(find.textContaining('4 filas'), findsWidgets);
    expect(find.textContaining('2 de principios activos'), findsOneWidget);
    expect(find.textContaining('2 de marcas'), findsOneWidget);
  });

  testWidgets('muestra chips de advertencias sin overflow', (tester) async {
    await _pump(
      tester,
      TablaDosisScreen(
        tabla: _tabla([
          _fila(
            0,
            advertencias: const [
              'Advertencia larga de prueba para verificar chips',
              'Otra advertencia',
            ],
          ),
        ]),
      ),
    );

    expect(
      find.text('Advertencia larga de prueba para verificar chips'),
      findsOneWidget,
    );
    expect(find.text('Otra advertencia'), findsOneWidget);
    expect(find.byType(Chip), findsWidgets);
  });

  test('el canal de integración descarta las marcas antes de armar la tabla', () {
    final tabla = TablaDosis.desde(
      principios: FarmacologicoCatalog.parse(_farmacologico),
      marcas: pautasVisibles(
        ManufacturerPautaCatalog.parse(_marcas).pautas,
        canal: 'integration',
      ),
    );

    expect(tabla.deMarcas, 0);
    expect(tabla.dePrincipios, 2);
  });
}
