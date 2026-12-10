import 'package:supabase_flutter/supabase_flutter.dart';
import '../domain/dose_record.dart';
import '../domain/dosis_farmacologica.dart';
import '../domain/pauta_farmacologica.dart';
import '../domain/quantity.dart';
import 'local_dose_record_store.dart';

/// Explicit server persistence. No local success or background clinical writes.
class SupabaseDoseRecordStore implements SharedDoseRecordStore {
  SupabaseDoseRecordStore(this.client, {required this.clinicId});
  final SupabaseClient client;
  final String clinicId;
  @override
  Future<DoseRecord> save(DoseRecord record) async {
    if (record.patientId == null || record.clinicId != clinicId) {
      throw StateError('Elige un paciente de esta clínica.');
    }
    final result = await client.rpc(
      'record_vet_dose_calculation',
      params: {
        'p_clinic_id': clinicId,
        'p_patient_id': record.patientId,
        'p_calculation': {
          'pauta_id': record.pautaId,
          'selected_species': record.especie,
          'catalog_version': record.catalogVersion,
          'source_snapshot': record.sourceSnapshot,
          'peso_kg': record.pesoKg.replaceAll(',', '.'),
          if (record.concentracionMgMl != null)
            'concentracion_mg_ml': record.concentracionMgMl!.replaceAll(
              ',',
              '.',
            ),
        },
        'p_operation_id': record.id,
      },
    );
    final saved = doseRecordFromRow(Map<String, dynamic>.from(result as Map));
    if (saved.clinicId != clinicId || saved.patientId != record.patientId) {
      throw const FormatException('El servidor devolvió otro contexto.');
    }
    return saved;
  }

  @override
  Future<DoseWorkspace> workspace(String patientId, {int limit = 50}) async {
    final raw = await client.rpc(
      'vet_dose_calculation_workspace',
      params: {
        'p_clinic_id': clinicId,
        'p_patient_id': patientId,
        'p_limit': limit,
      },
    );
    if (raw is! Map ||
        raw['schema_version'] != 1 ||
        raw['clinic_id'] != clinicId ||
        raw['patient_id'] != patientId ||
        raw['can_record'] is! bool ||
        raw['records'] is! List) {
      throw const FormatException(
        'No se pudo verificar el historial de cálculos.',
      );
    }
    final records = <DoseRecord>[
      for (final row in raw['records'] as List)
        doseRecordFromRow(Map<String, dynamic>.from(row as Map)),
    ];
    if (records.any(
      (r) => r.clinicId != clinicId || r.patientId != patientId,
    )) {
      throw const FormatException('El historial pertenece a otro contexto.');
    }
    return DoseWorkspace(
      canRecord: raw['can_record'] as bool,
      records: records,
    );
  }

  @override
  Future<List<DoseRecord>> forPatient(
    String patientId, {
    int limit = 50,
  }) async => (await workspace(patientId, limit: limit)).records;
  @override
  Future<List<DoseRecord>> recent({int limit = 50}) async => const [];
}

DoseRecord doseRecordFromRow(Map<String, dynamic> row) {
  final source = Map<String, dynamic>.from(row['source_snapshot'] as Map);
  final pauta = PautaFarmacologica.read(source);
  final peso = Quantity.parse(row['peso_kg'] as String);
  final dosis = calcularDosisFarmacologica(pauta: pauta, peso: peso);
  // Preserve historical rows even when a new safety guard disallows their
  // source. They remain read-only and visibly flagged by DoseRecord.resumen;
  // do not recalculate an unsupported unit, or hide the whole patient history.
  String historicalResult() {
    final low = row['resultado_min'], high = row['resultado_max'];
    final unit = row['resultado_unidad'];
    if (low == null || high == null || unit is! String) {
      return 'Resultado histórico no recalculado.';
    }
    return '$low–$high $unit';
  }

  final concentration = row['concentracion_mg_ml'] == null
      ? null
      : Quantity.parse(row['concentracion_mg_ml'] as String);
  final volume = dosis == null || concentration == null || !pauta.porMasa
      ? null
      : volumenDeEmpaque(
          dosisMg: dosis.minimas,
          dosisMaximaMg: dosis.maximas,
          concentracionMgMl: concentration,
        );
  final created = DateTime.parse(row['created_at'] as String);
  return DoseRecord(
    id: row['id'] as String,
    createdAt: created,
    syncedAt: created,
    clinicId: row['clinic_id'] as String,
    patientId: row['patient_id'] as String,
    actorId: row['created_by'] as String,
    actorLabel: row['created_by_label'] as String? ?? '',
    catalogVersion: row['catalog_version'] as String,
    sourceSnapshot: source,
    principio: row['principio'] as String,
    pautaId: pauta.id,
    indicacion: pauta.indicacion,
    especie: row['especie'] as String,
    via: pauta.via ?? '',
    intervalo: pauta.intervalo ?? '',
    dosisLiteral: pauta.dosisTexto,
    cita: pauta.cita,
    pesoKg: row['peso_kg'] as String,
    resultadoMg: dosis?.texto ?? historicalResult(),
    concentracionMgMl: concentration?.display(places: 9),
    resultadoMl: volume?.texto,
  );
}
