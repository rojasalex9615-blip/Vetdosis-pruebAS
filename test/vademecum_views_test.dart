import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/calculations/data/reference_library_repository.dart';
import 'package:vetdosis_pro/modules/calculations/presentation/reference_library_screen.dart';
import 'package:vetdosis_pro/modules/doses/data/catalog_repository.dart';
import 'package:vetdosis_pro/modules/doses/data/personal_dose_repository.dart';
import 'package:vetdosis_pro/modules/doses/domain/catalog.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/presentation/commercial_package_dose_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/farmacologico_views.dart';
import 'package:vetdosis_pro/modules/doses/presentation/vademecum_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/vademecum_views.dart';

const _pautasJson = '''
{"schema_version":1,"note":"","pautas":[
  {"id":"a","product_name":"PRODUCTO A","manufacturer":"LAB A",
   "product_url":"https://example.test/a",
   "ingredients":"Fenbendazol + Prazicuantel","dose_amount":"1",
   "dose_unit":"mL","dose_reference":"por 10 kg de peso",
   "rule":"proporcional al peso","species":"Caninos",
   "literal":"1 mL por 10 kg"},
  {"id":"b","product_name":"PRODUCTO B","manufacturer":"LAB B",
   "product_url":"https://example.test/b","ingredients":"Fenbendazol",
   "dose_amount":"5","dose_unit":"mg","dose_reference":"por 1 kg",
   "rule":"proporcional al peso","species":"Bovinos","literal":"5 mg/kg"}
]}
''';

String _pautasGrandes(int cuantas) {
  final items = [
    for (var i = 0; i < cuantas; i++)
      '{"id":"p$i","product_name":"PRODUCTO $i","manufacturer":"LAB $i",'
          '"product_url":"https://example.test/p$i","ingredients":"Agente $i",'
          '"dose_amount":"1","dose_unit":"mL","dose_reference":"por 10 kg de peso",'
          '"rule":"proporcional al peso","species":"Caninos",'
          '"literal":"1 mL por 10 kg"}',
  ];
  return '{"schema_version":1,"note":"","pautas":[${items.join(',')}]}';
}

const _pautasPorEspecieJson = '''
{"schema_version":1,"note":"","pautas":[
  {"id":"c1","product_name":"FLUNIVET","manufacturer":"LAB C",
   "product_url":"https://example.test/flunivet",
   "ingredients":"Flunixin meglumine","dose_amount":"1","dose_unit":"mL",
   "dose_reference":"por 10 kg de peso","rule":"proporcional al peso",
   "species":"Caninos","literal":"1 mL por 10 kg"},
  {"id":"c2","product_name":"FLUNIVET","manufacturer":"LAB C",
   "product_url":"https://example.test/flunivet",
   "ingredients":"Flunixin meglumine","dose_amount":"2","dose_unit":"mL",
   "dose_reference":"por 10 kg de peso","rule":"proporcional al peso",
   "species":"Bovinos","literal":"2 mL por 10 kg"}
]}
''';

const _farmacologicoJson = '''
{"schema_version":1,"version":"prueba","farmacos":[
  {"id":"F1","principio_activo":"Fenbendazol","grupo_clasificacion":"II"},
  {"id":"F2","principio_activo":"Oxitetraciclina","grupo_clasificacion":null},
  {"id":"F3","principio_activo":"Prazicuantel","grupo_clasificacion":"I"}],
 "dosis":[
  {"id":"D1","id_farmaco":"F1","especie":"Perro y gato","especies":["Perro","Gato"],
   "indicacion":"Parásitos","dosis_original":"50","unidad_original":"mg/kg",
   "dosis_min":"50","dosis_max":"50","base_calculo":"masa","via":"oral",
   "autor":"Ramsey, I. (ed.) / BSAVA","anio":2017,"edicion_pagina":"274"},
  {"id":"D2","id_farmaco":"F2","especie":"Bovino","especies":["Bovino"],
   "indicacion":"Neumonía","dosis_original":"5","unidad_original":"mg/kg",
   "dosis_min":"5","dosis_max":"10","base_calculo":"masa","via":"i.m."}]}
''';

String _farmacologicoGrande(int cuantos) {
  final farmacos = [
    for (var i = 0; i < cuantos; i++)
      '{"id":"F$i","principio_activo":"Agente $i"}',
  ];
  final dosis = [
    for (var i = 0; i < cuantos; i++)
      '{"id":"D$i","id_farmaco":"F$i","especies":["Perro"],'
          '"dosis_original":"1","unidad_original":"mg/kg","dosis_min":"1",'
          '"base_calculo":"masa"}',
  ];
  return '{"schema_version":1,"version":"prueba","farmacos":'
      '[${farmacos.join(',')}],"dosis":[${dosis.join(',')}]}';
}

class _FailingPersonal implements PersonalDoseRepository {
  @override
  Future<List<PersonalDoseEntry>> list(String clinicId) async =>
      throw StateError('sin conexion');

  @override
  Future<void> create(
    String clinicId,
    Map<String, dynamic> payload, {
    required bool share,
  }) async => throw StateError('sin conexion');

  @override
  Future<void> review(String id, {required bool approve}) async =>
      throw StateError('sin conexion');
}

class _EmptyCatalog implements CatalogRepository {
  @override
  Future<DoseCatalog> load() async => DoseCatalog.parse(
    '{"schema_version":1,"catalog_version":"0.1.0",'
    '"estado":"sin verificar","fuentes":[],"farmacos":[]}',
  );
}

class _LibraryFixture implements ReferenceLibraryRepository {
  final sections = <String>[];

  @override
  Future<ReferenceLibraryPage> list(
    String clinicId,
    String section,
    String search,
    int offset,
  ) async {
    sections.add(section);
    return const ReferenceLibraryPage([], 0);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ManufacturerPautaCatalog catalog;
  late FarmacologicoCatalog farmacologico;

  setUpAll(() async {
    catalog = ManufacturerPautaCatalog.parse(_pautasJson);
    farmacologico = FarmacologicoCatalog.parse(_farmacologicoJson);
  });

  test('El índice agrupa por principio activo y no pierde pautas', () {
    final index = indexByIngredient(catalog.pautas);
    expect(
      index.map((i) => i.name),
      containsAll(['Fenbendazol', 'Prazicuantel']),
    );
    final fenbendazol = index.firstWhere((i) => i.name == 'Fenbendazol');
    expect(fenbendazol.pautas.length, 2);
    expect(fenbendazol.products.length, 2);
    final prazicuantel = index.firstWhere((i) => i.name == 'Prazicuantel');
    expect(prazicuantel.pautas.single.productName, 'PRODUCTO A');
  });

  testWidgets('El vademécum por principio activo filtra por nombre', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VademecumFarmacologicoView(
              catalog: farmacologico,
              marcas: catalog.pautas,
              query: 'fenben',
            ),
          ),
        ),
      ),
    );
    expect(find.text('Fenbendazol'), findsOneWidget);
    expect(find.text('Prazicuantel'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('La ficha del principio muestra la dosis con su cita', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VademecumFarmacologicoView(
              catalog: farmacologico,
              marcas: catalog.pautas,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Fenbendazol'));
    await tester.pumpAndSettle();
    expect(find.text('50 mg/kg'), findsOneWidget);
    expect(find.textContaining('p. 274'), findsOneWidget);
    expect(find.textContaining('Grupo II'), findsWidgets);
  });

  testWidgets('La ficha nombra las marcas que contienen el principio', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VademecumFarmacologicoView(
              catalog: farmacologico,
              marcas: catalog.pautas,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Fenbendazol'));
    await tester.pumpAndSettle();
    expect(find.textContaining('PRODUCTO A'), findsWidgets);
    expect(find.textContaining('PRODUCTO B'), findsOneWidget);
    expect(find.textContaining('Marcas que lo contienen (2)'), findsOneWidget);
  });

  testWidgets('El vademécum comercial filtra por nombre comercial', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VademecumCommercialView(
              pautas: catalog.pautas,
              query: 'producto a',
            ),
          ),
        ),
      ),
    );
    expect(find.text('PRODUCTO A'), findsOneWidget);
    expect(find.text('PRODUCTO B'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('La biblioteca ofrece los dos vademécums sin consultar la base', (
    tester,
  ) async {
    final fixture = _LibraryFixture();
    await tester.pumpWidget(
      MaterialApp(
        home: ReferenceLibraryScreen(
          repository: fixture,
          clinicId: 'synthetic-clinic',
          pautas: catalog,
          farmacologico: farmacologico,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Vademécum por fármaco'), findsOneWidget);
    await tester.ensureVisible(find.text('Vademécum por nombre comercial'));
    await tester.tap(find.text('Vademécum por nombre comercial'));
    await tester.pumpAndSettle();
    expect(find.textContaining('productos comerciales'), findsOneWidget);
    expect(fixture.sections, ['fisiologia']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('La pantalla del vademécum separa las dos calculadoras', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VademecumScreen(
              catalog: _EmptyCatalog(),
              pautas: catalog,
              farmacologico: farmacologico,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Por principio activo'), findsOneWidget);
    expect(find.text('Por nombre comercial'), findsOneWidget);
    await tester.tap(find.text('Por nombre comercial'));
    await tester.pumpAndSettle();
    expect(find.textContaining('productos comerciales'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'los catálogos incluidos se leen aunque falle la nube de fichas',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: VademecumScreen(
                catalog: _EmptyCatalog(),
                personal: _FailingPersonal(),
                clinicId: 'synthetic-clinic',
                userId: 'user-a',
                pautas: catalog,
                farmacologico: farmacologico,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('No se pudo cargar el vademécum'),
        findsNothing,
      );
      expect(find.text('Por principio activo'), findsOneWidget);
      await tester.tap(find.text('Por nombre comercial'));
      await tester.pumpAndSettle();
      expect(find.textContaining('productos comerciales'), findsOneWidget);
      expect(find.text('PRODUCTO A'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('El vademécum cabe en un teléfono estrecho', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VademecumScreen(
              catalog: _EmptyCatalog(),
              pautas: catalog,
              farmacologico: farmacologico,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('El adelanto no esconde el resto del índice', (tester) async {
    final grande = FarmacologicoCatalog.parse(_farmacologicoGrande(30));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VademecumFarmacologicoView(catalog: grande),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Mostrando 25 de 30'), findsOneWidget);
    await tester.ensureVisible(find.text('Ver los 30 principios activos'));
    await tester.tap(find.text('Ver los 30 principios activos'));
    await tester.pumpAndSettle();
    expect(find.text('Agente 29'), findsOneWidget);
  });

  testWidgets('El vademécum comercial tampoco esconde productos', (
    tester,
  ) async {
    final grande = ManufacturerPautaCatalog.parse(_pautasGrandes(25));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VademecumCommercialView(pautas: grande.pautas),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Mostrando 20 de 25'), findsOneWidget);
    await tester.ensureVisible(find.text('Ver los 25 productos'));
    await tester.tap(find.text('Ver los 25 productos'));
    await tester.pumpAndSettle();
    expect(find.text('PRODUCTO 24'), findsOneWidget);
  });

  test('El filtro de especie agrupa los textos libres de la fuente', () {
    expect(
      gruposDeEspecie('Caninos y felinos'),
      containsAll(['Caninos', 'Felinos']),
    );
    expect(
      gruposDeEspecie('Perros y gatos'),
      containsAll(['Caninos', 'Felinos']),
    );
    expect(gruposDeEspecie('Cerdos'), ['Porcinos']);
    expect(gruposDeEspecie('Bovinos'), ['Bovinos']);
    expect(gruposDeEspecie('no especificado'), ['Sin especificar']);
  });

  testWidgets('El índice cuenta las marcas junto al principio activo', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VademecumFarmacologicoView(
              catalog: farmacologico,
              marcas: catalog.pautas,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('marca(s)'), findsWidgets);
  });

  group('con el activo real', () {
    // Los activos se leen en setUpAll: dentro de testWidgets, loadString de un
    // archivo de más de 50 KB usa un isolate y el reloj falso no lo espera.
    late FarmacologicoCatalog real;
    late ManufacturerPautaCatalog marcas;

    setUpAll(() async {
      real = await FarmacologicoCatalog.load();
      marcas = await ManufacturerPautaCatalog.load();
    });

    testWidgets('buscar abre la ficha del principio', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: VademecumFarmacologicoView(
                catalog: real,
                marcas: marcas.pautas,
                query: 'xilacina',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Xilacina'), findsOneWidget);
      await tester.tap(find.text('Xilacina'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Grupo I'), findsWidgets);
      expect(find.textContaining('Dosis publicadas'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('El filtro de especie recorta el índice', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VademecumFarmacologicoView(catalog: farmacologico),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Fenbendazol'), findsOneWidget);
    expect(find.text('Oxitetraciclina'), findsOneWidget);
    await tester.tap(find.text('Bovino'));
    await tester.pumpAndSettle();
    expect(find.text('Oxitetraciclina'), findsOneWidget);
    expect(find.text('Fenbendazol'), findsNothing);
  });

  testWidgets('La pauta comercial elegida llega precargada al cálculo', (
    tester,
  ) async {
    final catalogo = ManufacturerPautaCatalog.parse(_pautasPorEspecieJson);
    await tester.pumpWidget(
      MaterialApp(
        home: PautaListScreen(
          title: 'FLUNIVET',
          pautas: catalogo.pautas,
          canCalculate: true,
        ),
      ),
    );
    expect(find.textContaining('Calcular Caninos'), findsOneWidget);
    expect(find.textContaining('Calcular Bovinos'), findsOneWidget);

    await tester.tap(find.textContaining('Calcular Bovinos'));
    await tester.pumpAndSettle();

    expect(find.text('Dosificar según el empaque'), findsOneWidget);
    expect(find.text(unvalidatedPautaNotice), findsOneWidget);
    expect(find.text('Bovinos'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('un rol sin cálculo entiende por qué no hay botones', (
    tester,
  ) async {
    final catalogo = ManufacturerPautaCatalog.parse(_pautasPorEspecieJson);
    await tester.pumpWidget(
      MaterialApp(
        home: PautaListScreen(
          title: 'FLUNIVET',
          pautas: catalogo.pautas,
          canCalculateAgent: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('no calcular dosis'), findsOneWidget);
    expect(find.textContaining('Calcular '), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('una pauta fija ofrece la calculadora para transcribirla', (
    tester,
  ) async {
    final catalogo = ManufacturerPautaCatalog.parse('''
{"schema_version":1,"note":"","pautas":[
  {"id":"f1","product_name":"PRODUCTO FIJO","manufacturer":"LAB F",
   "product_url":"https://example.test/f1","ingredients":"Agente",
   "presentation":"Frasco 10 mL","dose_amount":"1","dose_unit":"mL",
   "dose_reference":"por individuo","rule":"fija por animal",
   "species":"Caninos","literal":"1 mL por individuo"}
]}
''');
    await tester.pumpWidget(
      MaterialApp(
        home: PautaListScreen(
          title: 'PRODUCTO FIJO',
          pautas: catalogo.pautas,
          canCalculate: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Otros esquemas del fabricante'), findsOneWidget);
    final open = find.textContaining('Calcular Caninos');
    expect(open, findsOneWidget);
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(
      find.text('Esquema detectado: dosis fija por individuo'),
      findsOneWidget,
    );
    expect(find.text('Calcular esta pauta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('una pauta en mg/kg lleva su dosis al cálculo de volumen', (
    tester,
  ) async {
    final catalogo = ManufacturerPautaCatalog.parse('''
{"schema_version":1,"note":"","pautas":[
  {"id":"m1","product_name":"PRODUCTO MG","manufacturer":"LAB M",
   "product_url":"https://example.test/m1","ingredients":"Agente",
   "presentation":"Frasco 10 mL","dose_amount":"5","dose_unit":"mg",
   "dose_reference":"por 1 kg de peso","rule":"proporcional al peso",
   "species":"Caninos","literal":"5 mg por 1 kg de peso"}
]}
''');
    await tester.pumpWidget(
      MaterialApp(
        home: PautaListScreen(
          title: 'PRODUCTO MG',
          pautas: catalogo.pautas,
          canCalculate: true,
          canCalculateAgent: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final calculate = find.textContaining(
      'Calcular con la dosis del fabricante',
    );
    expect(calculate, findsOneWidget);
    await tester.tap(calculate);
    await tester.pumpAndSettle();
    expect(find.textContaining('Pauta de referencia:'), findsOneWidget);
    final dose = find.byWidgetPredicate(
      (w) =>
          w is TextField &&
          w.decoration?.labelText == 'Dosis indicada por el MVZ (mg/kg)',
    );
    expect(tester.widget<TextField>(dose).controller!.text, '5');
    expect(tester.takeException(), isNull);
  });
}
