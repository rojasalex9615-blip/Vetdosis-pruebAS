import '../domain/catalog_snapshot.dart';
import 'catalog_remote_source.dart';
import 'catalog_snapshot_store.dart';

enum CatalogSnapshotSource { bundled, cache, remote }

class CatalogSyncResult {
  const CatalogSyncResult({
    required this.snapshot,
    required this.source,
    required this.updated,
  });

  final CatalogSnapshot snapshot;
  final CatalogSnapshotSource source;
  final bool updated;
}

/// Repositorio offline-first del catálogo.
///
/// Orden de lectura: caché local → activo empaquetado → RPC autorizado. Un
/// fallo remoto nunca deja la app sin catálogo. Por defecto no sustituye un
/// catálogo con datos por una instantánea remota vacía; el llamador puede
/// habilitarlo cuando la revisión clínica haya publicado filas.
class CatalogSyncRepository {
  CatalogSyncRepository({
    required this.bundled,
    required this.store,
    this.remote,
  });

  final CatalogSnapshot bundled;
  final CatalogSnapshotStore store;
  final CatalogRemoteSource? remote;

  Future<CatalogSyncResult> load({
    required String clinicId,
    bool allowRemote = true,
    bool allowEmptyRemote = false,
  }) async {
    CatalogSnapshot current;
    var source = CatalogSnapshotSource.bundled;
    try {
      final cached = await store.read();
      current = cached ?? bundled;
      if (cached != null) source = CatalogSnapshotSource.cache;
    } catch (_) {
      current = bundled;
    }

    if (!allowRemote || remote == null) {
      return CatalogSyncResult(
        snapshot: current,
        source: source,
        updated: false,
      );
    }

    try {
      final response = await remote!.fetch(
        clinicId: clinicId,
        knownHash: current.sha256,
      );
      if (response.unchanged) {
        return CatalogSyncResult(
          snapshot: current,
          source: source,
          updated: false,
        );
      }
      final next = response.snapshot;
      if (next == null || next.sha256 == current.sha256) {
        return CatalogSyncResult(
          snapshot: current,
          source: source,
          updated: false,
        );
      }
      if (current.generatedAt != null &&
          next.generatedAt != null &&
          next.generatedAt!.isBefore(current.generatedAt!)) {
        return CatalogSyncResult(
          snapshot: current,
          source: source,
          updated: false,
        );
      }
      if (next.pautas.isEmpty &&
          current.pautas.isNotEmpty &&
          !allowEmptyRemote) {
        return CatalogSyncResult(
          snapshot: current,
          source: source,
          updated: false,
        );
      }
      try {
        await store.write(next);
      } catch (_) {
        // La caché es una optimización: si falla, seguimos con la instantánea.
      }
      return CatalogSyncResult(
        snapshot: next,
        source: CatalogSnapshotSource.remote,
        updated: true,
      );
    } catch (_) {
      return CatalogSyncResult(
        snapshot: current,
        source: source,
        updated: false,
      );
    }
  }
}
