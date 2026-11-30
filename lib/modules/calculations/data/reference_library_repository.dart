import 'package:supabase_flutter/supabase_flutter.dart';

class ReferenceLibraryPage {
  const ReferenceLibraryPage(this.items, this.total);
  final List<Map<String, dynamic>> items;
  final int total;
}

abstract interface class ReferenceLibraryRepository {
  Future<ReferenceLibraryPage> list(
    String clinicId,
    String section,
    String search,
    int offset,
  );
}

class SupabaseReferenceLibraryRepository implements ReferenceLibraryRepository {
  const SupabaseReferenceLibraryRepository(this.client);
  final SupabaseClient client;

  @override
  Future<ReferenceLibraryPage> list(
    String clinicId,
    String section,
    String search,
    int offset,
  ) async {
    final raw = await client.rpc('reference_review_list', params: {
      'p_clinic': clinicId,
      'p_section': section,
      'p_search': referenceSearchTerm(search),
      'p_offset': offset,
      'p_limit': 50,
    });
    final data = Map<String, dynamic>.from(raw as Map);
    return ReferenceLibraryPage(
      [for (final row in data['items'] as List) Map<String, dynamic>.from(row as Map)],
      data['total'] as int,
    );
  }
}

/// Equivalencias domésticas inequívocas; no fusiona taxones exóticos.
String referenceSpeciesKey(String value) {
  final key = value.trim().toLowerCase();
  return switch (key) {
    'perro' || 'perros' || 'canino' || 'canina' || 'caninos' || 'caninas' => 'canino',
    'gato' || 'gatos' || 'felino' || 'felina' || 'felinos' || 'felinas' => 'felino',
    'cerdo' || 'cerdos' || 'porcino' || 'porcina' || 'porcinos' || 'porcinas' => 'porcino',
    'bovino' || 'bovina' || 'bovinos' || 'bovinas' || 'vaca' || 'vacas' => 'bovino',
    'equino' || 'equina' || 'equinos' || 'equinas' || 'caballo' || 'caballos' => 'equino',
    'ovino' || 'ovina' || 'ovinos' || 'ovinas' || 'oveja' || 'ovejas' => 'ovino',
    'caprino' || 'caprina' || 'caprinos' || 'caprinas' || 'cabra' || 'cabras' => 'caprino',
    _ => key,
  };
}

// El RPC busca subcadenas: los radicales cubren género y plural.
String referenceSearchTerm(String value) => switch (referenceSpeciesKey(value)) {
  'canino' => 'canin',
  'felino' => 'felin',
  'porcino' => 'porcin',
  'bovino' => 'bovin',
  'equino' => 'equin',
  'ovino' => 'ovin',
  'caprino' => 'caprin',
  _ => value,
};
