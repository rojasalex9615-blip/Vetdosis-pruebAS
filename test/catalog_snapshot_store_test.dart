import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/catalog_sync/data/catalog_snapshot_store.dart';
import 'package:vetdosis_pro/modules/catalog_sync/domain/catalog_snapshot.dart';

CatalogSnapshot _snapshot() {
  final pautasJson = jsonEncode([
    {'id': 'a', 'review_status': 'validado'},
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

  test('escribe y recupera la instantánea', () async {
    final store = FileCatalogSnapshotStore(directory);
    final snapshot = _snapshot();

    await store.write(snapshot);
    final read = await store.read();

    expect(read, isNotNull);
    expect(read!.catalogVersion, snapshot.catalogVersion);
    expect(read.sha256, snapshot.sha256);
    expect(read.pautas, snapshot.pautas);
  });

  test('sin archivo devuelve null', () async {
    final store = FileCatalogSnapshotStore(directory);
    expect(await store.read(), isNull);
  });

  test('un archivo corrupto devuelve null', () async {
    final store = FileCatalogSnapshotStore(directory);
    await File(
      '${directory.path}/catalog_snapshot.v1.json',
    ).writeAsString('{no es json');

    expect(await store.read(), isNull);
  });
}
