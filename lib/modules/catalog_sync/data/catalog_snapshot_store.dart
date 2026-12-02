import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../domain/catalog_snapshot.dart';

class CatalogCacheEntry {
  const CatalogCacheEntry({required this.snapshot, required this.cachedAt});

  final CatalogSnapshot snapshot;
  final DateTime cachedAt;
}

abstract interface class CatalogSnapshotStore {
  Future<CatalogCacheEntry?> read();
  Future<void> write(CatalogSnapshot snapshot, {DateTime? now});
  Future<void> purge();
}

/// Clave de aislamiento de la caché. Incluye usuario, clínica y canal para que
/// una revocación o un cambio de espacio no reutilice datos de otra sesión.
String catalogScopeKey({
  required String userId,
  required String clinicId,
  required String channel,
}) => 'user:$userId|clinic:$clinicId|channel:$channel';

/// Guarda la última instantánea válida en disco, aislada por [scopeKey].
///
/// Una lectura corrupta o incompleta devuelve `null`: el repositorio cae al
/// activo empaquetado en vez de romper el arranque.
class FileCatalogSnapshotStore implements CatalogSnapshotStore {
  FileCatalogSnapshotStore(
    this.directory, {
    required this.scopeKey,
    this.fileName = 'catalog_snapshot.v1.json',
  });

  final Directory directory;
  final String scopeKey;
  final String fileName;

  static Future<FileCatalogSnapshotStore> appSupport({
    required String scopeKey,
    String fileName = 'catalog_snapshot.v1.json',
  }) async => FileCatalogSnapshotStore(
    await getApplicationSupportDirectory(),
    scopeKey: scopeKey,
    fileName: fileName,
  );

  String get _scopeHash => CatalogSnapshot.sha256Hex(scopeKey);

  File get _file => File(p.join(directory.path, '$fileName.$_scopeHash.json'));

  @override
  Future<CatalogCacheEntry?> read() async {
    try {
      final file = _file;
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) return null;
      final snapshot = CatalogSnapshot.fromJson(decoded);
      final cachedAt = DateTime.tryParse(
        (decoded['cached_at'] as String?)?.trim() ?? '',
      );
      return CatalogCacheEntry(
        snapshot: snapshot,
        cachedAt:
            cachedAt ??
            snapshot.generatedAt ??
            DateTime.fromMillisecondsSinceEpoch(0),
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(CatalogSnapshot snapshot, {DateTime? now}) async {
    await directory.create(recursive: true);
    final temp = File('${_file.path}.tmp');
    final payload = {
      ...snapshot.toJson(),
      'cached_at': (now ?? DateTime.now()).toUtc().toIso8601String(),
    };
    await temp.writeAsString(jsonEncode(payload), flush: true);
    await temp.rename(_file.path);
  }

  @override
  Future<void> purge() async {
    for (final file in [_file, File('${_file.path}.tmp')]) {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {
        // La purga es best-effort; no debe tumbar la pantalla.
      }
    }
  }
}
