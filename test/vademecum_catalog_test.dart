import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_remote_source.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_snapshot_store.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_sync_repository.dart';
import 'package:vetdosis_pro/modules/catalog_sync/domain/catalog_snapshot.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/domain/vademecum_catalog.dart';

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

class _FakeRemote implements CatalogRemoteSource {
  CatalogRemoteResponse response = const CatalogRemoteResponse(unchanged: true);
  Object? error;

  @override
  Future<CatalogRemoteResponse> fetch({
    required String clinicId,
    String? knownHash,
  }) async {
    if (error != null) throw error!;
    return response;
  }
}

Map<String, dynamic> _row({
  required String id,
  required String species,
  String productUrl = 'https://www.diccionarioveterinarioplm.com/x',
  String reviewStatus = 'validado',
  String source = 'remote',
  String doseAmount = '1',
  String doseUnit = 'mL',
  String doseReference = 'por kg de peso vivo',
}) => {
  'id': id,
  'product_name': 'Producto $id',
  'manufacturer': 'Laboratorio',
  'product_url': productUrl,
  'presentation': 'Frasco',
  'registro': 'Q-0000-000',
  'ingredients': 'Principio',
  'ingredient_amount': '10',
  'ingredient_unit': 'mg',
  'ingredient_base': 'por mL',
  'species': species,
  'stage': 'no especificado',
  'indication': 'Indicación',
  'age_weight_limits': 'no especificado',
  'literal': '1 mL por kg de peso vivo',
  'route': 'Intramuscular',
  'dose_amount': doseAmount,
  'dose_unit': doseUnit,
  'dose_reference': doseReference,
  'rule': 'proporcional al peso',
  'interval': 'cada 24 h',
  'duration': '3 días',
  'applications': '3',
  'repeat_conditions': 'no especificado',
  'site_max': 'no especificado',
  'weight_bands': 'no aplica',
  'tablet_split': 'no aplica',
  'contraindications': 'ninguna',
  'withdrawal': 'no aplica',
  'evidence_url': 'https://www.diccionarioveterinarioplm.com/x',
  'evidence_section': 'DOSIS',
  'consulted_at': '2026-11-01',
  'discrepancies': 'ninguna',
  'state': 'Pauta documentada',
  'notes': 'Nota',
  'review_status': reviewStatus,
  'source': source,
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

ManufacturerPautaCatalog _pending(List<Map<String, dynamic>> rows) =>
    ManufacturerPautaCatalog(
      rows.map(ManufacturerPauta.read).toList(growable: false),
      'Activo local',
    );

void main() {
  final empty = _snapshot(const []);

  test('combina validadas y pendientes con etiquetas', () async {
    final store = _MemoryStore()
      ..value = _snapshot([_row(id: 'V1', species: 'Bovinos')]);
    final sync = CatalogSyncRepository(bundled: empty, store: store);
    final loader = VademecumCatalogLoader(
      sync: sync,
      pendingLoader: () async => _pending([
        _row(id: 'P1', species: 'Caninos', reviewStatus: 'pending', source: 'local'),
      ]),
    );

    final catalog = await loader.load(clinicId: 'c1', authorized: true);

    expect(catalog.validatedCount, 1);
    expect(catalog.pendingCount, 1);
    expect(catalog.entries.first.isValidated, isTrue);
    expect(catalog.entries.last.reviewStatus, CatalogReviewStatus.pending);
    expect(catalog.entries.last.source, 'local');
  });

  test('conserva las dos variantes del mismo id sin colapsarlas', () async {
    final store = _MemoryStore()
      ..value = _snapshot([
        _row(id: 'HEMOSTOPK', species: 'Equinos'),
      ]);
    final sync = CatalogSyncRepository(bundled: empty, store: store);
    final loader = VademecumCatalogLoader(
      sync: sync,
      pendingLoader: () async => _pending([
        _row(
          id: 'HEMOSTOPK',
          species: 'Perros y gatos',
          reviewStatus: 'pending',
          source: 'local',
        ),
      ]),
    );

    final catalog = await loader.load(clinicId: 'c1', authorized: true);

    expect(catalog.entries.length, 2);
    expect(catalog.entries.map((p) => p.species).toSet(), {
      'Equinos',
      'Perros y gatos',
    });
    expect(
      catalog.entries.every(
        (p) => p.warnings.contains('id_pauta duplicado'),
      ),
      isTrue,
    );
  });

  test('prefiere la variante validada idéntica y cuenta la reemplazada', () async {
    final row = _row(id: 'V1', species: 'Bovinos');
    final store = _MemoryStore()..value = _snapshot([row]);
    final sync = CatalogSyncRepository(bundled: empty, store: store);
    final loader = VademecumCatalogLoader(
      sync: sync,
      pendingLoader: () async => _pending([
        {...row, 'review_status': 'pending', 'source': 'local'},
      ]),
    );

    final catalog = await loader.load(clinicId: 'c1', authorized: true);

    expect(catalog.entries.length, 1);
    expect(catalog.entries.single.isValidated, isTrue);
    expect(catalog.supersededPending, 1);
  });

  test('un vacío autorizado no oculta las pendientes', () async {
    final store = _MemoryStore()..value = empty;
    final sync = CatalogSyncRepository(bundled: empty, store: store);
    final loader = VademecumCatalogLoader(
      sync: sync,
      pendingLoader: () async => _pending([
        _row(id: 'P1', species: 'Caninos', reviewStatus: 'pending', source: 'local'),
        _row(id: 'P2', species: 'Felinos', reviewStatus: 'pending', source: 'local'),
      ]),
    );

    final catalog = await loader.load(clinicId: 'c1', authorized: true);

    expect(catalog.validatedEmpty, isTrue);
    expect(catalog.remoteError, isFalse);
    expect(catalog.validatedCount, 0);
    expect(catalog.pendingCount, 2);
  });

  test('un error remoto no convierte las pendientes en validadas', () async {
    final store = _MemoryStore();
    final remote = _FakeRemote()..error = StateError('sin red');
    final sync = CatalogSyncRepository(
      bundled: empty,
      store: store,
      remote: remote,
    );
    final loader = VademecumCatalogLoader(
      sync: sync,
      pendingLoader: () async => _pending([
        _row(id: 'P1', species: 'Caninos', reviewStatus: 'pending', source: 'local'),
      ]),
    );

    final catalog = await loader.load(clinicId: 'c1', authorized: true);

    expect(catalog.remoteError, isTrue);
    expect(catalog.validatedCount, 0);
    expect(catalog.pendingCount, 1);
    expect(catalog.entries.single.isValidated, isFalse);
  });

  test('sin autorización purga y solo deja pendientes', () async {
    final store = _MemoryStore()
      ..value = _snapshot([_row(id: 'V1', species: 'Bovinos')]);
    final sync = CatalogSyncRepository(bundled: empty, store: store);
    final loader = VademecumCatalogLoader(
      sync: sync,
      pendingLoader: () async => _pending([
        _row(id: 'P1', species: 'Caninos', reviewStatus: 'pending', source: 'local'),
      ]),
    );

    final catalog = await loader.load(clinicId: 'c1', authorized: false);

    expect(catalog.authorized, isFalse);
    expect(catalog.validatedCount, 0);
    expect(catalog.pendingCount, 1);
    expect(store.value, isNull);
  });

  test('agrega avisos de integridad sin borrar la pauta', () async {
    final store = _MemoryStore()..value = empty;
    final sync = CatalogSyncRepository(bundled: empty, store: store);
    final loader = VademecumCatalogLoader(
      sync: sync,
      pendingLoader: () async => _pending([
        {
          ..._row(
            id: 'P1',
            species: 'Caninos',
            reviewStatus: 'pending',
            source: 'local',
          ),
          'product_url': 'https://otro.example/x',
          'state': 'estado raro',
          'rule': 'regla rara',
          'literal': '',
        },
      ]),
    );

    final catalog = await loader.load(clinicId: 'c1', authorized: true);

    expect(catalog.entries.single.warnings, isNotEmpty);
    expect(catalog.entries.single.productName, 'Producto P1');
  });

  test('conserva duplicados exactos y los marca', () async {
    final store = _MemoryStore()..value = empty;
    final sync = CatalogSyncRepository(bundled: empty, store: store);
    final duplicate = _row(
      id: 'D1',
      species: 'Bovinos',
      reviewStatus: 'pending',
      source: 'local',
    );
    final loader = VademecumCatalogLoader(
      sync: sync,
      pendingLoader: () async => _pending([duplicate, duplicate]),
    );

    final catalog = await loader.load(clinicId: 'c1', authorized: true);

    expect(catalog.entries.length, 2);
    expect(
      catalog.entries.every(
        (p) => p.warnings.contains('id_pauta duplicado'),
      ),
      isTrue,
    );
  });

  test('el activo real conserva 1.197 filas y sus duplicados', () async {
    final raw = File(
      'assets/clinical/manufacturer_pautas.v1.json',
    ).readAsStringSync();
    final asset = ManufacturerPautaCatalog.parse(raw);
    final store = _MemoryStore()..value = empty;
    final sync = CatalogSyncRepository(bundled: empty, store: store);
    final loader = VademecumCatalogLoader(
      sync: sync,
      pendingLoader: () async => asset,
    );

    final catalog = await loader.load(clinicId: 'c1', authorized: true);

    expect(catalog.entries.length, 1197);
    expect(catalog.pendingCount, 1197);
    final counts = <String, int>{};
    for (final pauta in catalog.entries) {
      counts[pauta.id] = (counts[pauta.id] ?? 0) + 1;
    }
    expect(counts['HEMOSTOPK-EQ-NOAGUDA'], 2);
    expect(counts['HEMOSTOPK-PERROS-GATOS'], 2);
    expect(
      catalog.entries
          .where((p) => p.warnings.contains('id_pauta duplicado'))
          .length,
      4,
    );
  });
}
