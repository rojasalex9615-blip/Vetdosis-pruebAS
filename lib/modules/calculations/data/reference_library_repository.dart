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

abstract interface class ConsolidatedReferenceRepository {
  Future<ReferenceLibraryPage> listConsolidated(
    String clinicId,
    String section,
    String search,
    int offset, {
    String? parentKey,
  });
}

class SupabaseReferenceLibraryRepository
    implements ReferenceLibraryRepository, ConsolidatedReferenceRepository {
  const SupabaseReferenceLibraryRepository(this.client);
  final SupabaseClient client;

  @override
  Future<ReferenceLibraryPage> listConsolidated(
    String clinicId,
    String section,
    String search,
    int offset, {
    String? parentKey,
  }) async {
    final raw = await client.rpc('consolidated_reference_list_v1', params: {
      'p_clinic': clinicId,
      'p_section': section,
      'p_search': referenceSearchTerm(search),
      'p_offset': offset,
      'p_limit': 30,
      'p_parent_key': parentKey,
    });
    final data = Map<String, dynamic>.from(raw as Map);
    if (data['documentary_only'] != true || data['section'] != section) {
      throw StateError('Unexpected reference contract');
    }
    final rows = [
      for (final row in data['items'] as List)
        Map<String, dynamic>.from(row as Map),
    ];
    if (rows.any((row) =>
        row['clinical_calculation_allowed'] != false ||
        row['patient_assignment_allowed'] != false ||
        row['automatic_interpretation_allowed'] != false)) {
      throw StateError('Unsafe reference contract');
    }
    return ReferenceLibraryPage(rows, data['total'] as int);
  }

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
