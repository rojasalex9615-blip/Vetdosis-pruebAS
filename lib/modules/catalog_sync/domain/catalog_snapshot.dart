import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;

/// Instantánea versionada del catálogo autorizado para uso offline.
///
/// El servidor entrega `pautas_json` como texto y `sha256` sobre ese mismo
/// texto. Así el cliente verifica exactamente los bytes recibidos, sin depender
/// del orden de claves de JSON.
class CatalogSnapshot {
  CatalogSnapshot({
    required this.schemaVersion,
    required this.catalogVersion,
    required this.generatedAt,
    required this.sha256,
    required this.pautasJson,
    required this.pautas,
  });

  static const schema = 'catalog_snapshot.v1';

  final String schemaVersion;
  final String catalogVersion;
  final DateTime? generatedAt;
  final String sha256;
  final String pautasJson;
  final List<Map<String, dynamic>> pautas;

  factory CatalogSnapshot.fromJson(Map<String, dynamic> json) {
    final schemaVersion = (json['schema_version'] as String?)?.trim() ?? '';
    if (schemaVersion != schema) {
      throw const FormatException('Instantánea de catálogo incompatible.');
    }
    final catalogVersion = (json['catalog_version'] as String?)?.trim() ?? '';
    if (catalogVersion.isEmpty) {
      throw const FormatException('Instantánea sin versión de catálogo.');
    }
    final rawPautas = json['pautas_json'];
    if (rawPautas is! String) {
      throw const FormatException('Instantánea sin pautas.');
    }
    final expected = (json['sha256'] as String?)?.trim() ?? '';
    final actual = sha256Hex(rawPautas);
    if (expected.isEmpty || expected != actual) {
      throw const FormatException('La instantánea no coincide con su hash.');
    }
    final decoded = jsonDecode(rawPautas);
    if (decoded is! List ||
        decoded.any((item) => item is! Map<String, dynamic>)) {
      throw const FormatException('Pautas inválidas.');
    }
    return CatalogSnapshot(
      schemaVersion: schemaVersion,
      catalogVersion: catalogVersion,
      generatedAt: DateTime.tryParse(
        (json['generated_at'] as String?)?.trim() ?? '',
      ),
      sha256: actual,
      pautasJson: rawPautas,
      pautas: List.unmodifiable(decoded.cast<Map<String, dynamic>>()),
    );
  }

  Map<String, dynamic> toJson() => {
    'schema_version': schemaVersion,
    'catalog_version': catalogVersion,
    if (generatedAt != null)
      'generated_at': generatedAt!.toUtc().toIso8601String(),
    'sha256': sha256,
    'pautas_json': pautasJson,
  };

  static String sha256Hex(String text) =>
      crypto.sha256.convert(utf8.encode(text)).toString();
}
