import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/catalog_sync/domain/catalog_snapshot.dart';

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
  test('parsea una instantánea y conserva procedencia y revisión', () {
    final snapshot = _snapshot([
      {
        'id': 'grok_pautas:1',
        'review_status': 'validado',
        'payload': {'nombre_comercial': 'Producto'},
      },
    ], generatedAt: DateTime.utc(2026, 12, 2));

    expect(snapshot.schemaVersion, CatalogSnapshot.schema);
    expect(snapshot.catalogVersion, 'v1');
    expect(snapshot.generatedAt, DateTime.utc(2026, 12, 2));
    expect(snapshot.pautas, hasLength(1));
    expect(snapshot.pautas.single['id'], 'grok_pautas:1');
    expect(snapshot.pautas.single['review_status'], 'validado');
  });

  test('rechaza un esquema desconocido', () {
    expect(
      () => CatalogSnapshot.fromJson({
        'schema_version': 'otro',
        'catalog_version': 'v1',
        'sha256': CatalogSnapshot.sha256Hex('[]'),
        'pautas_json': '[]',
      }),
      throwsFormatException,
    );
  });

  test('rechaza un hash que no corresponde al texto', () {
    expect(
      () => CatalogSnapshot.fromJson({
        'schema_version': CatalogSnapshot.schema,
        'catalog_version': 'v1',
        'sha256': '00',
        'pautas_json': '[]',
      }),
      throwsFormatException,
    );
  });

  test('rechaza pautas que no son una lista de objetos', () {
    final pautasJson = jsonEncode(['no es un objeto']);
    expect(
      () => CatalogSnapshot.fromJson({
        'schema_version': CatalogSnapshot.schema,
        'catalog_version': 'v1',
        'sha256': CatalogSnapshot.sha256Hex(pautasJson),
        'pautas_json': pautasJson,
      }),
      throwsFormatException,
    );
  });

  test('toJson conserva el mismo hash y contenido', () {
    final original = _snapshot([
      {'id': 'a', 'review_status': 'validado'},
    ]);
    final copy = CatalogSnapshot.fromJson(original.toJson());
    expect(copy.sha256, original.sha256);
    expect(copy.pautasJson, original.pautasJson);
    expect(copy.pautas, original.pautas);
  });
}
