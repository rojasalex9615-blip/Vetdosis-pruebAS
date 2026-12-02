import 'package:supabase_flutter/supabase_flutter.dart';

import 'bundled_catalog_snapshot.dart';
import 'catalog_remote_source.dart';
import 'catalog_snapshot_store.dart';
import 'catalog_sync_repository.dart';

Future<CatalogSyncRepository> createCatalogSyncRepository({
  required String userId,
  required String clinicId,
  required String channel,
  bool offline = false,
  SupabaseClient? client,
}) async {
  final bundled = await loadBundledCatalogSnapshot();
  final store = await FileCatalogSnapshotStore.appSupport(
    scopeKey: catalogScopeKey(
      userId: userId,
      clinicId: clinicId,
      channel: channel,
    ),
  );
  return CatalogSyncRepository(
    bundled: bundled,
    store: store,
    remote: offline
        ? null
        : SupabaseCatalogRemoteSource(client ?? Supabase.instance.client),
  );
}
