import '../../catalog_sync/data/catalog_sync_repository.dart';
import 'manufacturer_pauta.dart';

/// Catálogo combinado del vademécum.
///
/// [validated] viene de la instantánea autorizada del servidor; [pending] es
/// el activo local de investigación. Nunca se asciende una pauta local: la
/// etiqueta de cada entrada conserva su estado real.
class VademecumCatalog {
  const VademecumCatalog({
    required this.entries,
    required this.note,
    required this.validatedCount,
    required this.pendingCount,
    required this.validatedEmpty,
    required this.remoteError,
    required this.authorized,
    required this.source,
    required this.supersededPending,
  });

  final List<ManufacturerPauta> entries;
  final String note;
  final int validatedCount;
  final int pendingCount;
  final bool validatedEmpty;
  final bool remoteError;
  final bool authorized;
  final CatalogSnapshotSource source;
  final int supersededPending;

  List<ManufacturerPauta> get validated =>
      entries.where((p) => p.isValidated).toList(growable: false);

  List<ManufacturerPauta> get pending =>
      entries.where((p) => !p.isValidated).toList(growable: false);

  List<ManufacturerPauta> forProduct(String productUrl) => entries
      .where((p) => p.productUrl == productUrl)
      .toList(growable: false);
}

class VademecumCatalogLoader {
  const VademecumCatalogLoader({
    required this.sync,
    required this.pendingLoader,
  });

  final CatalogSyncRepository sync;
  final Future<ManufacturerPautaCatalog> Function() pendingLoader;

  Future<VademecumCatalog> load({
    required String clinicId,
    required bool authorized,
    bool allowRemote = true,
    bool includePending = true,
  }) async {
    final pending = includePending
        ? await pendingLoader()
        : ManufacturerPautaCatalog(const [], '');

    final result = await sync.load(
      clinicId: clinicId,
      authorized: authorized,
      allowRemote: allowRemote,
    );

    final validated = <ManufacturerPauta>[];
    for (final row in result.snapshot.pautas) {
      final pauta = ManufacturerPauta.read(row);
      if (pauta.id.isEmpty || pauta.productUrl.isEmpty) continue;
      validated.add(pauta);
    }

    final validatedByKey = <String, List<ManufacturerPauta>>{};
    for (final pauta in validated) {
      validatedByKey.putIfAbsent(pauta.variantKey, () => []).add(pauta);
    }
    final pendingByKey = <String, List<ManufacturerPauta>>{};
    for (final pauta in pending.pautas) {
      pendingByKey.putIfAbsent(pauta.variantKey, () => []).add(pauta);
    }

    var superseded = 0;
    final merged = <ManufacturerPauta>[];
    for (final entry in validatedByKey.entries) {
      merged.addAll(entry.value);
      superseded += pendingByKey[entry.key]?.length ?? 0;
    }
    for (final entry in pendingByKey.entries) {
      if (validatedByKey.containsKey(entry.key)) continue;
      merged.addAll(entry.value);
    }

    final idCounts = <String, int>{};
    for (final pauta in merged) {
      idCounts[pauta.id] = (idCounts[pauta.id] ?? 0) + 1;
    }

    final entries = <ManufacturerPauta>[];
    for (final pauta in merged) {
      entries.add(
        pauta.withWarnings(
          pauta.integrityWarnings(
            duplicateId: (idCounts[pauta.id] ?? 0) > 1,
          ),
        ),
      );
    }
    entries.sort((a, b) {
      if (a.isValidated != b.isValidated) return a.isValidated ? -1 : 1;
      final byName = a.productName.toLowerCase().compareTo(
        b.productName.toLowerCase(),
      );
      if (byName != 0) return byName;
      return a.variantKey.compareTo(b.variantKey);
    });

    return VademecumCatalog(
      entries: List.unmodifiable(entries),
      note: pending.note,
      validatedCount: entries.where((p) => p.isValidated).length,
      pendingCount: entries.where((p) => !p.isValidated).length,
      validatedEmpty: result.authorizedEmpty,
      remoteError: result.hasError,
      authorized: result.authorized,
      source: result.source,
      supersededPending: superseded,
    );
  }
}
