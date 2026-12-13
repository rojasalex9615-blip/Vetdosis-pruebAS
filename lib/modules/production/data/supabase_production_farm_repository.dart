import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/production_farm.dart';
import '../domain/farm_registry.dart';

/// Lectura de los datos reales de la granja para el Dashboard Pecuario.
///
/// El registro de granjas y la asignación de lotes pasan por RPC.
///
/// Todas las consultas van acotadas por `clinic_id` ademas de por RLS: si una
/// politica se afloja, la consulta sigue sin cruzar datos de otra cuenta.
class SupabaseProductionFarmRepository
    implements ProductionFarmRepository, FarmRegistry {
  const SupabaseProductionFarmRepository(this.client);
  final SupabaseClient client;

  @override
  Future<List<RegisteredFarm>> farms(
    String clinic,
    String user,
    String species,
  ) async {
    final rows = await client
        .from('produccion_granjas')
        .select('id,name,identifier,location')
        .eq('clinic_id', clinic)
        .eq('created_by', user)
        .eq('species_group', species)
        .order('name');
    return rows
        .map(
          (r) => RegisteredFarm(
            r['id'] as String,
            r['name'] as String,
            identifier: r['identifier'] as String,
            location: r['location'] as String,
          ),
        )
        .toList();
  }

  @override
  Future<String> createFarm(
    String clinic,
    String species,
    Map<String, String> data,
    String operation,
  ) async {
    final result = await client.rpc(
      'produccion_granja_guardar',
      params: {
        'p_clinic': clinic,
        'p_group': species,
        'p_data': data,
        'p_operation': operation,
      },
    );
    return result as String;
  }

  @override
  Future<void> assignBatch(String clinic, String batch, String farm) async {
    await client.rpc(
      'produccion_granja_asignar',
      params: {'p_clinic': clinic, 'p_lote': batch, 'p_granja': farm},
    );
  }

  @override
  Future<FarmSnapshot> load(
    String clinicId, {
    required List<String> especies,
  }) async {
    // Pestaña sin especie en el catalogo (hoy, Equinos): no hay nada que
    // consultar y devolver vacio es la respuesta correcta, no un error.
    if (especies.isEmpty) return const FarmSnapshot();

    // Las dos lecturas no dependen entre si: se lanzan a la vez y se esperan
    // despues, asi el panel aguarda un viaje en lugar de dos encadenados.
    final (lotes, defs) = await (
      _lotes(clinicId, especies),
      _metricas(especies),
    ).wait;

    // Eventos y registros cuelgan de los lotes: sin lotes no hay nada que
    // pedir, y asi nos ahorramos dos consultas en el caso vacio, que hoy es
    // el habitual.
    if (lotes.isEmpty) {
      return FarmSnapshot(metricDefs: defs);
    }

    final ids = lotes.map((l) => l.id).toList();
    final (eventos, registros) = await (
      _eventos(clinicId, ids),
      _registros(clinicId, ids),
    ).wait;

    return FarmSnapshot(
      batches: lotes,
      events: eventos,
      records: registros,
      metricDefs: defs,
    );
  }

  Future<List<FarmBatch>> _lotes(String clinicId, List<String> especies) async {
    final rows = await client
        .from('lotes_produccion')
        .select(
          'id,codigo,nombre,especie,proposito,sistema,fecha_inicio,'
          'cabezas,identificador_hato,estado,atributos,created_by',
        )
        .eq('clinic_id', clinicId)
        .inFilter('especie', especies)
        .order('fecha_inicio', ascending: false);
    return rows
        .map((r) => FarmBatch.read(Map<String, dynamic>.from(r)))
        .toList();
  }

  Future<List<FarmEvent>> _eventos(
    String clinicId,
    List<String> loteIds,
  ) async {
    final rows = await client
        .from('produccion_eventos')
        .select('id,lote_id,fecha,tipo,subtipo,animales_afectados,detalle')
        .eq('clinic_id', clinicId)
        .inFilter('lote_id', loteIds)
        .order('fecha');
    return rows
        .map((r) => FarmEvent.read(Map<String, dynamic>.from(r)))
        .toList();
  }

  Future<List<FarmRecord>> _registros(
    String clinicId,
    List<String> loteIds,
  ) async {
    final rows = await client
        .from('produccion_registros')
        .select('id,lote_id,fecha,metricas')
        .eq('clinic_id', clinicId)
        .inFilter('lote_id', loteIds)
        .order('fecha');
    return rows
        .map((r) => FarmRecord.read(Map<String, dynamic>.from(r)))
        .toList();
  }

  /// Catalogo de referencia: no lleva `clinic_id` porque es igual para todos.
  Future<List<FarmMetricDef>> _metricas(List<String> especies) async {
    final rows = await client
        .from('produccion_metricas')
        .select('especie,clave,etiqueta,unidad,minimo,maximo')
        .inFilter('especie', especies)
        .order('clave');
    return rows
        .map((r) => FarmMetricDef.read(Map<String, dynamic>.from(r)))
        .toList();
  }
}
