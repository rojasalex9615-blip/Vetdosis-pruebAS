import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_snapshot_store.dart';
import 'package:vetdosis_pro/modules/catalog_sync/domain/catalog_snapshot.dart';

CatalogSnapshot _snapshot({String id = 'a'}) {
  final pautasJson = jsonEncode([
    {'id': id, 'review_status': 'validado'},
  ]);
  return CatalogSnapshot.fromJson({
    'schema_version': CatalogSnapshot.schema,
    'catalog_version': 'v1',
    'generated_at': '2026-12-02T00:00:00Z',
    'sha256': CatalogSnapshot.sha256Hex(pautasJson),
    'pautas_json': pautasJson,
  });
}

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('catalog_sync_test');
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  test('escribe y recupera la instantánea con su fecha de caché', () async {
    final store = FileCatalogSnapshotStore(directory, scopeKey: 'user:a');
    final snapshot = _snapshot();
    final now = DateTime.utc(2026, 12, 2, 10);

    await store.write(snapshot, now: now);
    final entry = await store.read();

    expect(entry, isNotNull);
    expect(entry!.snapshot.catalogVersion, snapshot.catalogVersion);
    expect(entry.snapshot.sha256, snapshot.sha256);
    expect(entry.snapshot.pautas, snapshot.pautas);
    expect(entry.cachedAt, now);
  });

  test('sin archivo devuelve null', () async {
    final store = FileCatalogSnapshotStore(directory, scopeKey: 'user:a');
    expect(await store.read(), isNull);
  });

  test('un archivo corrupto devuelve null', () async {
    final store = FileCatalogSnapshotStore(directory, scopeKey: 'user:a');
    await store.write(_snapshot());
    final file = directory
        .listSync()
        .whereType<File>()
        .singleWhere((f) => f.path.endsWith('.json'));
    await file.writeAsString('{no es json');

    expect(await store.read(), isNull);
  });

  test('aísla la caché por usuario, clínica y canal', () async {
    final first = FileCatalogSnapshotStore(
      directory,
      scopeKey: catalogScopeKey(
        userId: 'u1',
        clinicId: 'c1',
        channel: 'beta',
      ),
    );
    final second = FileCatalogSnapshotStore(
      directory,
      scopeKey: catalogScopeKey(
        userId: 'u2',
        clinicId: 'c1',
        channel: 'beta',
      ),
    );

    await first.write(_snapshot(id: 'privado'));

    expect((await first.read())?.snapshot.pautas.single['id'], 'privado');
    expect(await second.read(), isNull);
  });

  test('purga la instantánea del ámbito', () async {
    final first = FileCatalogSnapshotStore(directory, scopeKey: 'user:a');
    final second = FileCatalogSnapshotStore(directory, scopeKey: 'user:b');
    await first.write(_snapshot());
    await second.write(_snapshot());

    await first.purge();

    expect(await first.read(), isNull);
    expect(await second.read(), isNotNull);
  });
}
