import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_remote_source.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_snapshot_store.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_sync_repository.dart';
import 'package:vetdosis_pro/modules/catalog_sync/domain/catalog_snapshot.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_review_gate.dart';
import 'package:vetdosis_pro/modules/doses/domain/tabla_dosis.dart';

/// Invariantes que la consolidación #202 no debe perder al reunir #175 y #176.
///
/// No prueban la UI: fijan el contrato de seguridad (canal, fuentes, offline)
/// que la pantalla consume.

class _MemoryStore implements CatalogSnapshotStore {
  CatalogSnapshot? value;
  int writes = 0;
  int purges = 0;

  @override
  Future<CatalogCacheEntry?> read() async {
    final snapshot = value;
    return snapshot == null
        ? null
        : CatalogCacheEntry(snapshot: snapshot, cachedAt: DateTime.utc(2026, 12, 2));
  }

  @override
  Future<void> write(CatalogSnapshot snapshot, {DateTime? now}) async {
    writes++;
    value = snapshot;
  }

  @override
  Future<void> purge() async {
    purges++;
    value = null;
  }
}

class _FakeRemote implements CatalogRemoteSource {
  int calls = 0;
  Object? error;
  CatalogRemoteResponse response = const CatalogRemoteResponse(unchanged: true);

  @override
  Future<CatalogRemoteResponse> fetch({
    required String clinicId,
    String? knownHash,
  }) async {
    calls++;
    if (error != null) throw error!;
    return response;
  }
}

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

ManufacturerPauta _pauta({
  required String id,
  required bool validated,
  String literal = '1 mL por kg de peso vivo',
  String species = 'Caninos',
}) => ManufacturerPauta.read({
  'id': id,
  'product_name': 'PRODUCTO $id',
  'manufacturer': 'LAB',
  'product_url': 'https://www.diccionarioveterinarioplm.com/$id',
  'ingredients': 'Fenbendazol',
  'species': species,
  'literal': literal,
  'dose_amount': '1',
  'dose_unit': 'mL',
  'dose_reference': 'por kg de peso vivo',
  'rule': 'proporcional al peso',
  'state': 'Pauta documentada',
  'review_status': validated ? 'validado' : 'pendiente',
  'source': validated ? 'remote' : 'local',
});

void main() {
  group('canal', () {
    test('integración oculta pendientes pero conserva las validadas', () {
      final validated = _pauta(id: 'v', validated: true);
      final pending = _pauta(id: 'p', validated: false);

      final visible = pautasVisibles([validated, pending], canal: 'integration');

      expect(visible.map((p) => p.id), ['v']);
      expect(visible.single.isValidated, isTrue);
    });

    test('beta muestra las dos, sin ascender la pendiente', () {
      final validated = _pauta(id: 'v', validated: true);
      final pending = _pauta(id: 'p', validated: false);

      final visible = pautasVisibles([validated, pending], canal: 'beta');

      expect(visible.map((p) => p.id), ['v', 'p']);
      expect(visible.last.reviewStatus, CatalogReviewStatus.pending);
    });
  });

  group('fuentes', () {
    test('la tabla no funde principio y marca en una sola fila', () {
      final principios = FarmacologicoCatalog.parse(
        '{"schema_version":1,"version":"t","farmacos":['
        '{"id":"F1","principio_activo":"Fenbendazol"}],"dosis":['
        '{"id":"D1","id_farmaco":"F1","especie":"Bovino","especies":["Bovino"],'
        '"dosis_min":"5","dosis_max":"5","base_calculo":"masa","via":"i.m.",'
        '"estado_normalizacion":"verificada"}]}',
      );
      final marcas = [_pauta(id: 'm', validated: false, species: 'Caninos')];

      final tabla = TablaDosis.desde(principios: principios, marcas: marcas);

      expect(tabla.filas.length, 2);
      expect(tabla.dePrincipios, 1);
      expect(tabla.deMarcas, 1);
      final principio = tabla.filas.firstWhere(
        (f) => f.origen == OrigenDosis.principio,
      );
      final marca = tabla.filas.firstWhere(
        (f) => f.origen == OrigenDosis.marca,
      );
      expect(principio.nombreComercial, '—');
      expect(marca.principioActivo, contains('Fenbendazol'));
    });

    test('la tabla armada desde pautasVisibles no incluye pendientes en integración', () {
      final principios = FarmacologicoCatalog.parse(
        '{"schema_version":1,"version":"t","farmacos":[],"dosis":[]}',
      );
      final validated = _pauta(id: 'v', validated: true);
      final pending = _pauta(id: 'p', validated: false);

      final visibles = pautasVisibles(
        [validated, pending],
        canal: 'integration',
      );
      final tabla = TablaDosis.desde(principios: principios, marcas: visibles);

      expect(tabla.deMarcas, 1);
      expect(
        tabla.filas.single.nombreComercial,
        'PRODUCTO v',
      );
    });

    test('la posología literal se conserva tal cual en la fila de marca', () {
      const literal = '2 mL por cada 10 kg, repetir a los 14 días';
      final tabla = TablaDosis.desde(
        principios: FarmacologicoCatalog.parse(
          '{"schema_version":1,"version":"t","farmacos":[],"dosis":[]}',
        ),
        marcas: [_pauta(id: 'm', validated: false, literal: literal)],
      );

      expect(tabla.filas.single.dosis, literal);
    });
  });

  group('offline y aislamiento', () {
    test('sin autorización purga la caché y no llama a la red', () async {
      final store = _MemoryStore()..value = _snapshot([]);
      final remote = _FakeRemote();
      final repository = CatalogSyncRepository(
        bundled: _snapshot([]),
        store: store,
        remote: remote,
      );

      final result = await repository.load(
        clinicId: 'c1',
        authorized: false,
      );

      expect(result.authorized, isFalse);
      expect(remote.calls, 0);
      expect(store.purges, 1);
      expect(store.value, isNull);
    });

    test('offline no consulta la red y conserva la copia local', () async {
      final cached = _snapshot([
        {'id': 'cached'},
      ]);
      final store = _MemoryStore()..value = cached;
      final remote = _FakeRemote();
      final repository = CatalogSyncRepository(
        bundled: _snapshot([]),
        store: store,
        remote: remote,
      );

      final result = await repository.load(
        clinicId: 'c1',
        authorized: true,
        allowRemote: false,
      );

      expect(remote.calls, 0);
      expect(result.snapshot, cached);
      expect(result.source, CatalogSnapshotSource.cache);
    });

    test('la clave de ámbito separa usuario, clínica y canal', () {
      final a = catalogScopeKey(userId: 'u1', clinicId: 'c1', channel: 'beta');
      final b = catalogScopeKey(userId: 'u1', clinicId: 'c1', channel: 'integration');
      final c = catalogScopeKey(userId: 'u2', clinicId: 'c1', channel: 'beta');

      expect(a, isNot(b));
      expect(a, isNot(c));
    });

    test('una instantánea con hash roto no se acepta', () {
      expect(
        () => CatalogSnapshot.fromJson({
          'schema_version': CatalogSnapshot.schema,
          'catalog_version': 'v1',
          'sha256': 'no-coincide',
          'pautas_json': '[]',
        }),
        throwsFormatException,
      );
    });
  });
}
