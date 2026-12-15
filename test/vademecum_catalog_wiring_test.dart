import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_snapshot_store.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_sync_repository.dart';
import 'package:vetdosis_pro/modules/catalog_sync/domain/catalog_snapshot.dart';
import 'package:vetdosis_pro/modules/doses/data/catalog_repository.dart';
import 'package:vetdosis_pro/modules/doses/domain/catalog.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/presentation/vademecum_screen.dart';

class _EmptyCatalog implements CatalogRepository {
  @override
  Future<DoseCatalog> load() async => DoseCatalog.parse(
    '{"schema_version":1,"catalog_version":"0.1.0",'
    '"estado":"sin verificar","fuentes":[],"farmacos":[]}',
  );
}

class _MemoryStore implements CatalogSnapshotStore {
  CatalogSnapshot? value;

  @override
  Future<CatalogCacheEntry?> read() async {
    final snapshot = value;
    return snapshot == null
        ? null
        : CatalogCacheEntry(
            snapshot: snapshot,
            cachedAt: DateTime.utc(2026, 12, 2),
          );
  }

  @override
  Future<void> write(CatalogSnapshot snapshot, {DateTime? now}) async {
    value = snapshot;
  }

  @override
  Future<void> purge() async {
    value = null;
  }
}

Map<String, dynamic> _row({
  required String id,
  required String productName,
  required String reviewStatus,
}) => {
  'id': id,
  'product_name': productName,
  'manufacturer': 'LAB',
  'product_url': 'https://example.test/$id',
  'species': 'Caninos',
  'literal': '1 mL por 10 kg',
  'dose_amount': '1',
  'dose_unit': 'mL',
  'dose_reference': 'por 10 kg de peso',
  'rule': 'proporcional al peso',
  'state': 'Pauta documentada',
  'review_status': reviewStatus,
  'source': reviewStatus == 'validado' ? 'remote' : 'local',
};

CatalogSnapshot _snapshot(List<Map<String, dynamic>> pautas) {
  final pautasJson = jsonEncode(pautas);
  return CatalogSnapshot.fromJson({
    'schema_version': CatalogSnapshot.schema,
    'catalog_version': 'v1',
    'generated_at': '2026-12-02T00:00:00Z',
    'sha256': CatalogSnapshot.sha256Hex(pautasJson),
    'pautas_json': pautasJson,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('El vademécum inyecta validadas y conserva pendientes', (
    tester,
  ) async {
    final store = _MemoryStore()
      ..value = _snapshot([
        _row(id: 'V', productName: 'PRODUCTO V', reviewStatus: 'validado'),
      ]);
    final sync = CatalogSyncRepository(
      bundled: _snapshot(const []),
      store: store,
    );
    final pending = ManufacturerPautaCatalog.parse(
      jsonEncode({
        'schema_version': 1,
        'note': 'Activo local',
        'pautas': [
          _row(id: 'P', productName: 'PRODUCTO P', reviewStatus: 'pendiente'),
        ],
      }),
    );
    final farmacologico = FarmacologicoCatalog.parse(
      '{"schema_version":1,"version":"test","farmacos":[],"dosis":[]}',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: VademecumScreen(
              catalog: _EmptyCatalog(),
              clinicId: 'c1',
              userId: 'u1',
              pautas: pending,
              farmacologico: farmacologico,
              catalogSync: sync,
              channel: 'beta',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Referencias por principio activo'), findsOneWidget);
    expect(find.text('Catálogo de fabricantes'), findsNothing);
    await tester.tap(find.text('Por nombre comercial'));
    await tester.pumpAndSettle();

    expect(
      find.text('1 validada(s) · 1 referencia(s) pendiente(s)'),
      findsOneWidget,
    );
    expect(find.text('Catálogo de fabricantes'), findsOneWidget);
    expect(find.text('Referencias por principio activo'), findsNothing);
    expect(find.text('Todas'), findsOneWidget);
    expect(find.text('Validadas'), findsOneWidget);
    expect(find.text('Pendientes'), findsOneWidget);
    expect(find.text('PRODUCTO V'), findsOneWidget);
    expect(find.text('PRODUCTO P'), findsOneWidget);

    await tester.tap(find.text('Validadas'));
    await tester.pumpAndSettle();
    expect(find.text('PRODUCTO V'), findsOneWidget);
    expect(find.text('PRODUCTO P'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Assistant commercial search can be edited without changing review status',
    (tester) async {
      final pending = ManufacturerPautaCatalog.parse(
        jsonEncode({
          'schema_version': 1,
          'note': 'test',
          'pautas': [
            _row(id: 'A', productName: 'MARCA ALFA', reviewStatus: 'pendiente'),
            _row(id: 'B', productName: 'MARCA BETA', reviewStatus: 'pendiente'),
          ],
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: VademecumScreen(
                catalog: _EmptyCatalog(),
                pautas: pending,
                commercial: true,
                initialQuery: 'Alfa',
                channel: 'beta',
                farmacologico: FarmacologicoCatalog.parse(
                  '{"schema_version":1,"version":"test","farmacos":[],"dosis":[]}',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Alfa'), findsOneWidget);
      expect(find.text('MARCA ALFA'), findsOneWidget);
      expect(find.text('MARCA BETA'), findsNothing);
      await tester.enterText(find.byType(TextField).last, '');
      await tester.pumpAndSettle();
      expect(find.text('MARCA BETA'), findsOneWidget);
      expect(find.text('MARCA ALFA'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
