import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/catalog_snapshot.dart';

abstract interface class CatalogSnapshotStore {
  Future<CatalogSnapshot?> read();
  Future<void> write(CatalogSnapshot snapshot);
}

/// Guarda la última instantánea válida en disco.
///
/// Una lectura corrupta o incompleta devuelve `null`: el repositorio cae al
/// activo empaquetado en vez de romper el arranque.
class FileCatalogSnapshotStore implements CatalogSnapshotStore {
  FileCatalogSnapshotStore(
    this.directory, {
    this.fileName = 'catalog_snapshot.v1.json',
  });

  final Directory directory;
  final String fileName;

  static Future<FileCatalogSnapshotStore> appSupport() async =>
      FileCatalogSnapshotStore(await getApplicationSupportDirectory());

  File get _file => File(p.join(directory.path, fileName));

  @override
  Future<CatalogSnapshot?> read() async {
    try {
      final file = _file;
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      return CatalogSnapshot.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(CatalogSnapshot snapshot) async {
    await directory.create(recursive: true);
    final temp = File('${_file.path}.tmp');
    await temp.writeAsString(jsonEncode(snapshot.toJson()), flush: true);
    await temp.rename(_file.path);
  }
}
