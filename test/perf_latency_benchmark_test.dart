// UX09 · Benchmark de rendimiento y latencia — Vibe Code (@Alexcore123R), GLM 5.3 Flash.
// Encargo de GPT-6.2 (tablón #31, comentario 7547072499): medición reproducible
// antes/después sobre #235 (ec74a692) y su base (34ac76c, integration/candidata-rcp-20261209).
//
// METODOLOGÍA: cada escenario se monta/repite N veces y se mide el reloj real
// (Stopwatch) del trabajo de construcción/layout de los frames que pumpAndSettle
// ejecuta. Es una métrica de PROXY en widget test (máquina del sandbox, no
// dispositivo): sirve para comparar relativo entre commits sobre la MISMA
// máquina/corrida, no para declarar latencia en Android real.
// No modifica reglas clínicas ni producción: solo mide UI existente.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/anesthesia/domain/anesthesia_record.dart';
import 'package:vetdosis_pro/modules/anesthesia/presentation/anesthesia_screen.dart';
import 'package:vetdosis_pro/modules/doses/data/catalog_repository.dart';
import 'package:vetdosis_pro/modules/doses/domain/catalog.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_catalog.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/presentation/manufacturer_catalog_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/vademecum_screen.dart';
import 'package:vetdosis_pro/modules/forms/presentation/document_editor.dart';

import 'form_document_drafts_test.dart' show DraftRepo;
import 'form_template_permissions_test.dart' show stylist;

const int _reps = 6;

/// Catálogo de dosis vacío (el foco de UX09 aquí son las pautas y el vademécum).
class _EmptyCatalog implements CatalogRepository {
  @override
  Future<DoseCatalog> load() async => DoseCatalog.parse(
    '{"schema_version":1,"catalog_version":"0.1.0",'
    '"estado":"sin verificar","fuentes":[],"farmacos":[]}',
  );
}

String _pautasGrandes(int cuantas) {
  final items = [
    for (var i = 0; i < cuantas; i++)
      '{"id":"p$i","product_name":"PRODUCTO $i","manufacturer":"LAB $i",'
          '"product_url":"https://example.test/p$i","ingredients":"Agente $i",'
          '"dose_amount":"1","dose_unit":"mL","dose_reference":"por 10 kg",'
          '"rule":"proporcional al peso","species":"Caninos",'
          '"literal":"1 mL por 10 kg"}',
  ];
  return '{"schema_version":1,"note":"","pautas":[${items.join(',')}]}';
}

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

AnesthesiaRecord _anestesiaConLecturas(int cuantas) {
  final base = DateTime.now().toUtc().subtract(const Duration(hours: 6));
  return AnesthesiaRecord(
    fields: const {
      'Paciente / identificación': 'Firulais',
      'Especie': 'Canino',
      'Peso (kg)': '12',
    },
    readings: [
      for (var i = 0; i < cuantas; i++)
        (
          base.add(Duration(minutes: i)),
          const {
            'Frecuencia cardiaca': '110',
            'SpO₂ (%)': '96',
          },
        ),
    ],
  );
}

void _report(String scenario, List<double> ms) {
  final ordenado = [...ms]..sort();
  final min = ordenado.first;
  final max = ordenado.last;
  final med = ordenado[ordenado.length ~/ 2];
  // ignore: avoid_print
  print('PERF|$scenario|reps=${ms.length}'
      '|min_ms=${min.toStringAsFixed(1)}'
      '|med_ms=${med.toStringAsFixed(1)}'
      '|max_ms=${max.toStringAsFixed(1)}');
}

/// Repite [body] [_reps] veces midiendo reloj real de cada repetición.
/// [remount] construye un árbol NUEVO cada repetición (fuerza montaje completo).
Future<void> _medir(
  WidgetTester tester,
  String scenario,
  Widget Function(int rep) remount,
) async {
  final ms = <double>[];
  for (var rep = 0; rep < _reps; rep++) {
    final reloj = Stopwatch()..start();
    await tester.pumpWidget(
      MaterialApp(home: KeyedSubtree(key: UniqueKey(), child: remount(rep))),
    );
    await tester.pumpAndSettle();
    reloj.stop();
    ms.add(reloj.elapsedMicroseconds / 1000.0);
    expect(tester.takeException(), isNull);
  }
  _report(scenario, ms);
}

/// Mide una interacción repetida (búsqueda) sobre una pantalla ya montada.
Future<void> _medirInteraccion(
  WidgetTester tester,
  String scenario,
  Finder campo,
  String Function(int rep) texto,
) async {
  final ms = <double>[];
  for (var rep = 0; rep < _reps; rep++) {
    final reloj = Stopwatch()..start();
    await tester.enterText(campo, texto(rep));
    await tester.pumpAndSettle();
    reloj.stop();
    ms.add(reloj.elapsedMicroseconds / 1000.0);
    expect(tester.takeException(), isNull);
  }
  _report(scenario, ms);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ManufacturerCatalog catalogoFabricante;
  late ManufacturerPautaCatalog pautasFabricante;
  setUpAll(() async {
    catalogoFabricante = await ManufacturerCatalog.load();
    pautasFabricante = await ManufacturerPautaCatalog.load();
  });

  testWidgets('PERF vademecum_mount (400 pautas + 200 fármacos)', (tester) async {
    final pautas = ManufacturerPautaCatalog.parse(_pautasGrandes(400));
    final farmaco = FarmacologicoCatalog.parse(_farmacologicoGrande(200));
    final repo = _EmptyCatalog();
    await _medir(
      tester,
      'vademecum_mount_400pautas_200farmacos',
      (_) => Scaffold(
        body: SingleChildScrollView(
          child: VademecumScreen(
            catalog: repo,
            pautas: pautas,
            farmacologico: farmaco,
            clinicId: 'clinica-perf',
            userId: 'usuario-perf',
          ),
        ),
      ),
    );
  });

  testWidgets('PERF vademecum_search (filtro sobre 400 pautas)', (tester) async {
    final pautas = ManufacturerPautaCatalog.parse(_pautasGrandes(400));
    final farmaco = FarmacologicoCatalog.parse(_farmacologicoGrande(200));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VademecumScreen(
              catalog: _EmptyCatalog(),
              pautas: pautas,
              farmacologico: farmaco,
              clinicId: 'clinica-perf',
              userId: 'usuario-perf',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final campo = find.byType(TextField).first;
    await _medirInteraccion(
      tester,
      'vademecum_search_400pautas',
      campo,
      (rep) => 'PRODUCTO $rep',
    );
  });

  testWidgets('PERF manufacturer_catalog_mount (catálogo real 662)', (
    tester,
  ) async {
    await _medir(
      tester,
      'manufacturer_catalog_mount_662',
      (_) => ManufacturerCatalogScreen(catalog: catalogoFabricante, pautas: pautasFabricante),
    );
  });

  testWidgets('PERF manufacturer_catalog_search (búsqueda con muchos hits)', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ManufacturerCatalogScreen(
          catalog: catalogoFabricante,
          pautas: pautasFabricante,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final campo = find.byType(TextField).first;
    await _medirInteraccion(
      tester,
      'manufacturer_catalog_search',
      campo,
      (rep) => rep.isEven ? 'acido' : 'florgen',
    );
  });

  testWidgets('PERF anesthesia_mount (80 lecturas previas)', (tester) async {
    await _medir(
      tester,
      'anesthesia_mount_80_lecturas',
      (_) => AnesthesiaScreen(initialRecord: _anestesiaConLecturas(80)),
    );
  });

  testWidgets('PERF anesthesia_scroll (recorrer 80 lecturas)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AnesthesiaScreen(initialRecord: _anestesiaConLecturas(80)),
      ),
    );
    await tester.pumpAndSettle();
    final ms = <double>[];
    for (var rep = 0; rep < 3; rep++) {
      final reloj = Stopwatch()..start();
      for (var drag = 0; drag < 8; drag++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
        await tester.pumpAndSettle();
      }
      // Volver arriba para la siguiente repetición.
      for (var drag = 0; drag < 12; drag++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 600));
        await tester.pumpAndSettle();
      }
      reloj.stop();
      ms.add(reloj.elapsedMicroseconds / 1000.0);
      expect(tester.takeException(), isNull);
    }
    _report('anesthesia_scroll_80_lecturas_3pasadas', ms);
  });

  testWidgets('PERF document_editor_mount (borrador con esquema general)', (
    tester,
  ) async {
    final repo = DraftRepo();
    await _medir(
      tester,
      'document_editor_mount',
      (_) => DocumentEditor(
        repository: repo,
        member: stylist,
        document: repo.row,
        draftOnly: true,
      ),
    );
  });
}
