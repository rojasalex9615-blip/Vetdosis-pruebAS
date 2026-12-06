import 'dart:convert';

import 'package:flutter/services.dart';

import '../domain/catalog_snapshot.dart';

const bundledCatalogSnapshotAsset = 'assets/clinical/catalog_snapshot.v1.json';

Future<CatalogSnapshot> loadBundledCatalogSnapshot() async {
  final raw = await rootBundle.loadString(bundledCatalogSnapshotAsset);
  final decoded = jsonDecode(raw);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Instantánea empaquetada inválida.');
  }
  return CatalogSnapshot.fromJson(decoded);
}
