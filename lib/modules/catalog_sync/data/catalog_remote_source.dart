import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/catalog_snapshot.dart';

class CatalogUnauthorizedException implements Exception {
  const CatalogUnauthorizedException([this.message = 'Catálogo no autorizado']);

  final String message;

  @override
  String toString() => 'CatalogUnauthorizedException: $message';
}

class CatalogRemoteResponse {
  const CatalogRemoteResponse({this.snapshot, this.unchanged = false});

  final CatalogSnapshot? snapshot;
  final bool unchanged;
}

abstract interface class CatalogRemoteSource {
  Future<CatalogRemoteResponse> fetch({
    required String clinicId,
    String? knownHash,
  });
}

/// Llama al RPC `catalog_snapshot`, que solo devuelve filas autorizadas.
class SupabaseCatalogRemoteSource implements CatalogRemoteSource {
  SupabaseCatalogRemoteSource(this.client);

  final SupabaseClient client;

  @override
  Future<CatalogRemoteResponse> fetch({
    required String clinicId,
    String? knownHash,
  }) async {
    try {
      final result = await client.rpc(
        'catalog_snapshot',
        params: {'p_clinic': clinicId, 'p_known_hash': knownHash},
      );
      if (result is! Map<String, dynamic>) {
        throw const FormatException('Respuesta de catálogo inválida.');
      }
      if (result['unchanged'] == true) {
        return const CatalogRemoteResponse(unchanged: true);
      }
      return CatalogRemoteResponse(snapshot: CatalogSnapshot.fromJson(result));
    } on PostgrestException catch (error) {
      if (error.code == '42501' ||
          error.message.contains('catalog_snapshot_access_denied')) {
        throw const CatalogUnauthorizedException();
      }
      rethrow;
    }
  }
}
