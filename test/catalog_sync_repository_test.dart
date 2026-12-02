import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_remote_source.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_snapshot_store.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_sync_repository.dart';
import 'package:vetdosis_pro/modules/catalog_sync/domain/catalog_snapshot.dart';

class _MemoryStore implements CatalogSnapshotStore {
  CatalogSnapshot? value;
  DateTime cachedAt = DateTime.utc(2026, 12, 2);
  Object? readError;
  Object? writeError;
  int purges = 0;

  @override
  Future<CatalogCacheEntry?> read() async {
    if (readError != null) throw readError!;
    final snapshot = value;
    return snapshot == null
        ? null
        : CatalogCacheEntry(snapshot: snapshot, cachedAt: cachedAt);
  }

  @override
  Future<void> write(CatalogSnapshot snapshot, {DateTime? now}) async {
    if (writeError != null) throw writeError!;
    value = snapshot;
    cachedAt = now ?? DateTime.now();
  }

  @override
  Future<void> purge() async {
    purges++;
    value = null;
  }
}

class _FakeRemote implements CatalogRemoteSource {
  CatalogRemoteResponse response = const CatalogRemoteResponse(unchanged: true);
  Object? error;
  int calls = 0;
  String? clinicId;
  String? knownHash;

  @override
  Future<CatalogRemoteResponse> fetch({
    required String clinicId,
    String? knownHash,
  }) async {
    calls++;
    this.clinicId = clinicId;
    this.knownHash = knownHash;
    if (error != null) throw error!;
    return response;
  }
}

CatalogSnapshot _snapshot(
  List<Map<String, dynamic>> pautas, {
  String version = 'v1',
  DateTime? generatedAt,
}) {
  final pautasJson = jsonEncode(pautas);
  return CatalogSnapshot.fromJson({
    'schema_version': CatalogSnapshot.schema,
    'catalog_version': version,
    if (generatedAt != null)
      'generated_at': generatedAt.toUtc().toIso8601String(),
    'sha256': CatalogSnapshot.sha256Hex(pautasJson),
    'pautas_json': pautasJson,
  });
}

void main() {
  const clinic = 'clinica-1';
  final bundled = _snapshot([
    {'id': 'bundled'},
  ], version: 'bundled');
  final cached = _snapshot([
    {'id': 'cached'},
  ], version: 'cached');
  final remote = _snapshot(
    [
      {'id': 'remote'},
    ],
    version: 'remote',
    generatedAt: DateTime.utc(2026, 12, 2),
  );

  test('sin caché ni remoto usa el activo empaquetado', () async {
    final repository = CatalogSyncRepository(
      bundled: bundled,
      store: _MemoryStore(),
    );

    final result = await repository.load(clinicId: clinic, authorized: true);

    expect(result.snapshot, bundled);
    expect(result.source, CatalogSnapshotSource.bundled);
    expect(result.updated, isFalse);
    expect(result.authorized, isTrue);
  });

  test('usa la caché local antes de llamar al remoto', () async {
    final store = _MemoryStore()..value = cached;
    final fake = _FakeRemote()
      ..response = const CatalogRemoteResponse(unchanged: true);
    final repository = CatalogSyncRepository(
      bundled: bundled,
      store: store,
      remote: fake,
    );

    final result = await repository.load(clinicId: clinic, authorized: true);

    expect(result.snapshot, cached);
    expect(result.source, CatalogSnapshotSource.cache);
    expect(fake.knownHash, cached.sha256);
  });

  test('guarda y devuelve la instantánea remota nueva', () async {
    final store = _MemoryStore()..value = cached;
    final fake = _FakeRemote()
      ..response = CatalogRemoteResponse(snapshot: remote);
    final repository = CatalogSyncRepository(
      bundled: bundled,
      store: store,
      remote: fake,
    );

    final result = await repository.load(clinicId: clinic, authorized: true);

    expect(result.snapshot, remote);
    expect(result.source, CatalogSnapshotSource.remote);
    expect(result.updated, isTrue);
    expect(store.value, remote);
  });

  test('un error remoto conserva la caché y la marca no confirmada', () async {
    final store = _MemoryStore()..value = cached;
    final fake = _FakeRemote()..error = StateError('sin red');
    final repository = CatalogSyncRepository(
      bundled: bundled,
      store: store,
      remote: fake,
    );

    final result = await repository.load(clinicId: clinic, authorized: true);

    expect(result.snapshot, cached);
    expect(result.source, CatalogSnapshotSource.cache);
    expect(result.updated, isFalse);
    expect(result.error, isNotNull);
    expect(result.stale, isTrue);
  });

  test('un vacío autorizado reemplaza la caché con datos', () async {
    final empty = _snapshot(
      [],
      version: 'empty',
      generatedAt: DateTime.utc(2026, 12, 3),
    );
    final store = _MemoryStore()..value = cached;
    final fake = _FakeRemote()
      ..response = CatalogRemoteResponse(snapshot: empty);
    final repository = CatalogSyncRepository(
      bundled: bundled,
      store: store,
      remote: fake,
    );

    final result = await repository.load(clinicId: clinic, authorized: true);

    expect(result.snapshot, empty);
    expect(result.source, CatalogSnapshotSource.remote);
    expect(result.updated, isTrue);
    expect(result.authorizedEmpty, isTrue);
    expect(store.value, empty);
  });

  test('no reemplaza una instantánea con datos por otra más antigua', () async {
    final current = _snapshot([
      {'id': 'current'},
    ], generatedAt: DateTime.utc(2026, 12, 2));
    final older = _snapshot([
      {'id': 'older'},
    ], generatedAt: DateTime.utc(2026, 12, 1));
    final store = _MemoryStore()..value = current;
    final fake = _FakeRemote()
      ..response = CatalogRemoteResponse(snapshot: older);
    final repository = CatalogSyncRepository(
      bundled: bundled,
      store: store,
      remote: fake,
    );

    final result = await repository.load(clinicId: clinic, authorized: true);

    expect(result.snapshot, current);
    expect(result.updated, isFalse);
    expect(result.error, isA<CatalogStaleSnapshotError>());
    expect(store.value, current);
  });

  test('una instantánea vacía no se bloquea por la regla anti-downgrade', () async {
    final empty = _snapshot(
      [],
      version: 'empty',
      generatedAt: DateTime.utc(2026, 12, 1),
    );
    final current = _snapshot([
      {'id': 'current'},
    ], generatedAt: DateTime.utc(2026, 12, 2));
    final store = _MemoryStore()..value = current;
    final fake = _FakeRemote()
      ..response = CatalogRemoteResponse(snapshot: empty);
    final repository = CatalogSyncRepository(
      bundled: bundled,
      store: store,
      remote: fake,
    );

    final result = await repository.load(clinicId: clinic, authorized: true);

    expect(result.snapshot, empty);
    expect(result.updated, isTrue);
    expect(result.authorizedEmpty, isTrue);
  });

  test('sin autorización purga la caché y no devuelve datos validados', () async {
    final store = _MemoryStore()..value = cached;
    final fake = _FakeRemote();
    final repository = CatalogSyncRepository(
      bundled: bundled,
      store: store,
      remote: fake,
    );

    final result = await repository.load(clinicId: clinic, authorized: false);

    expect(result.snapshot, bundled);
    expect(result.authorized, isFalse);
    expect(result.updated, isFalse);
    expect(store.value, isNull);
    expect(store.purges, 1);
    expect(fake.calls, 0);
  });

  test('un rechazo del RPC purga la caché', () async {
    final store = _MemoryStore()..value = cached;
    final fake = _FakeRemote()
      ..error = const CatalogUnauthorizedException();
    final repository = CatalogSyncRepository(
      bundled: bundled,
      store: store,
      remote: fake,
    );

    final result = await repository.load(clinicId: clinic, authorized: true);

    expect(result.snapshot, bundled);
    expect(result.authorized, isFalse);
    expect(result.error, isA<CatalogUnauthorizedException>());
    expect(store.value, isNull);
    expect(store.purges, 1);
  });

  test('marca la caché caducada', () async {
    final store = _MemoryStore()
      ..value = cached
      ..cachedAt = DateTime.utc(2026, 11, 20);
    final repository = CatalogSyncRepository(
      bundled: bundled,
      store: store,
      maxCacheAge: const Duration(days: 7),
      now: () => DateTime.utc(2026, 12, 2),
    );

    final result = await repository.load(
      clinicId: clinic,
      authorized: true,
      allowRemote: false,
    );

    expect(result.snapshot, cached);
    expect(result.stale, isTrue);
  });

  test('sin permiso remoto no llama a la red', () async {
    final fake = _FakeRemote();
    final repository = CatalogSyncRepository(
      bundled: bundled,
      store: _MemoryStore(),
      remote: fake,
    );

    final result = await repository.load(
      clinicId: clinic,
      authorized: true,
      allowRemote: false,
    );

    expect(fake.calls, 0);
    expect(result.snapshot, bundled);
  });

  test('una caché ilegible cae al activo empaquetado', () async {
    final store = _MemoryStore()..readError = const FormatException('corrupta');
    final repository = CatalogSyncRepository(bundled: bundled, store: store);

    final result = await repository.load(clinicId: clinic, authorized: true);

    expect(result.snapshot, bundled);
    expect(result.source, CatalogSnapshotSource.bundled);
  });
}
