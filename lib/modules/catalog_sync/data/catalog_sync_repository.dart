import '../domain/catalog_snapshot.dart';
import 'catalog_remote_source.dart';
import 'catalog_snapshot_store.dart';

enum CatalogSnapshotSource { bundled, cache, remote }

class CatalogStaleSnapshotError implements Exception {
  const CatalogStaleSnapshotError();

  @override
  String toString() => 'La instantánea remota es anterior a la cacheada.';
}

class CatalogSyncResult {
  const CatalogSyncResult({
    required this.snapshot,
    required this.source,
    required this.updated,
    required this.authorized,
    this.authorizedEmpty = false,
    this.stale = false,
    this.error,
  });

  final CatalogSnapshot snapshot;
  final CatalogSnapshotSource source;
  final bool updated;
  final bool authorized;
  final bool authorizedEmpty;
  final bool stale;
  final Object? error;

  bool get hasError => error != null;
}

/// Repositorio offline-first del catálogo autorizado.
///
/// Orden de lectura: caché del mismo usuario/clínica/canal → activo
/// empaquetado → RPC autorizado. Un vacío autorizado es una respuesta legítima
/// y reemplaza la caché; un error remoto conserva la copia local, pero la
/// marca como no confirmada. Si el usuario pierde autorización, la caché se
/// purga y no se devuelve como si siguiera vigente.
class CatalogSyncRepository {
  CatalogSyncRepository({
    required this.bundled,
    required this.store,
    this.remote,
    this.maxCacheAge = const Duration(days: 7),
    this.now,
  });

  final CatalogSnapshot bundled;
  final CatalogSnapshotStore store;
  final CatalogRemoteSource? remote;
  final Duration maxCacheAge;
  final DateTime Function()? now;

  DateTime _clock() => now?.call() ?? DateTime.now();

  Future<CatalogSyncResult> load({
    required String clinicId,
    required bool authorized,
    bool allowRemote = true,
  }) async {
    if (!authorized) {
      await _purgeQuietly();
      return CatalogSyncResult(
        snapshot: bundled,
        source: CatalogSnapshotSource.bundled,
        updated: false,
        authorized: false,
        authorizedEmpty: bundled.pautas.isEmpty,
      );
    }

    CatalogCacheEntry? cached;
    try {
      cached = await store.read();
    } catch (_) {
      cached = null;
    }
    final current = cached?.snapshot ?? bundled;
    final source = cached == null
        ? CatalogSnapshotSource.bundled
        : CatalogSnapshotSource.cache;
    final stale =
        cached != null && _clock().difference(cached.cachedAt) > maxCacheAge;

    if (!allowRemote || remote == null) {
      return CatalogSyncResult(
        snapshot: current,
        source: source,
        updated: false,
        authorized: true,
        authorizedEmpty: current.pautas.isEmpty,
        stale: stale,
      );
    }

    try {
      final response = await remote!.fetch(
        clinicId: clinicId,
        knownHash: current.sha256,
      );
      if (response.unchanged) {
        if (cached != null) {
          try {
            await store.write(current);
          } catch (_) {
            // La caché es una optimización; si falla, seguimos con la copia.
          }
        }
        return CatalogSyncResult(
          snapshot: current,
          source: source,
          updated: false,
          authorized: true,
          authorizedEmpty: current.pautas.isEmpty,
        );
      }
      final next = response.snapshot;
      if (next == null) {
        return CatalogSyncResult(
          snapshot: current,
          source: source,
          updated: false,
          authorized: true,
          authorizedEmpty: current.pautas.isEmpty,
          stale: stale,
        );
      }
      // Un vacío autorizado manda: no se bloquea por la regla anti-downgrade.
      // La regla solo protege contra un rollback de una instantánea con datos.
      if (next.pautas.isNotEmpty &&
          current.pautas.isNotEmpty &&
          current.generatedAt != null &&
          next.generatedAt != null &&
          next.generatedAt!.isBefore(current.generatedAt!)) {
        return CatalogSyncResult(
          snapshot: current,
          source: source,
          updated: false,
          authorized: true,
          authorizedEmpty: false,
          stale: stale,
          error: const CatalogStaleSnapshotError(),
        );
      }
      try {
        await store.write(next);
      } catch (_) {
        // La caché es una optimización; si falla, seguimos con la instantánea.
      }
      return CatalogSyncResult(
        snapshot: next,
        source: CatalogSnapshotSource.remote,
        updated: true,
        authorized: true,
        authorizedEmpty: next.pautas.isEmpty,
      );
    } on CatalogUnauthorizedException catch (error) {
      await _purgeQuietly();
      return CatalogSyncResult(
        snapshot: bundled,
        source: CatalogSnapshotSource.bundled,
        updated: false,
        authorized: false,
        authorizedEmpty: bundled.pautas.isEmpty,
        error: error,
      );
    } catch (error) {
      return CatalogSyncResult(
        snapshot: current,
        source: source,
        updated: false,
        authorized: true,
        authorizedEmpty: current.pautas.isEmpty,
        stale: true,
        error: error,
      );
    }
  }

  Future<void> purge() => _purgeQuietly();

  Future<void> _purgeQuietly() async {
    try {
      await store.purge();
    } catch (_) {
      // La purga es best-effort.
    }
  }
}
