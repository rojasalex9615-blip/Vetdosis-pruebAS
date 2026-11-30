import '../../forms/clinical/clinical_models.dart';

/// Identifies a persisted measurement. Selecting it does not validate a dose.
class RecordedPatientWeight {
  /// Stores a positive decimal weight in kilograms, normalizing commas to dots.
  ///
  /// Throws [FormatException] for invalid weight text or blank measurement,
  /// clinic, patient, case, performer, or recorder IDs.
  RecordedPatientWeight({
    required this.id,
    required this.clinicId,
    required this.patientId,
    required this.patientName,
    required this.caseId,
    required String kg,
    required this.observedAt,
    required this.performedBy,
    required this.recordedBy,
    required this.recordedAt,
  }) : kg = clinicalNumber(kg, 'weight') {
    if ([
      id,
      clinicId,
      patientId,
      caseId,
      performedBy,
      recordedBy,
    ].any((s) => s.trim().isEmpty)) {
      throw const FormatException('Medición de peso incompleta o inválida.');
    }
  }

  final String id, clinicId, patientId, patientName, caseId, kg;
  final String performedBy, recordedBy;
  final DateTime observedAt, recordedAt;

  /// Compares measurement identity, exact weight text, times, and authorship.
  ///
  /// Patient display names are excluded; numeric equivalence is not enough.
  bool sameMeasurement(RecordedPatientWeight other) =>
      id == other.id &&
      clinicId == other.clinicId &&
      patientId == other.patientId &&
      caseId == other.caseId &&
      kg == other.kg &&
      observedAt == other.observedAt &&
      performedBy == other.performedBy &&
      recordedBy == other.recordedBy &&
      recordedAt == other.recordedAt;
}

/// PostgreSQL snapshots return timestamp offsets; form input uses strict UTC.
///
/// Parses seconds and up to six fractional digits with Z or an explicit HH:mm
/// offset, returning UTC. Throws [FormatException] for invalid dates, times,
/// offsets, or missing time zone information.
DateTime recordedWeightInstant(String text) {
  final match = RegExp(
    r'^(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,6})?)(Z|[+-]\d{2}:\d{2})$',
  ).firstMatch(text);
  if (match == null) throw const FormatException('Hora de medición inválida.');
  clinicalInstant('${match[1]}Z');
  final zone = match[2]!;
  if (zone != 'Z' &&
      (int.parse(zone.substring(1, 3)) > 23 ||
          int.parse(zone.substring(4)) > 59)) {
    throw const FormatException('Zona horaria inválida.');
  }
  return DateTime.parse(text).toUtc();
}


/// Reads unreplaced, case-scoped kg measurements, newest observed first.
/// A malformed or cross-scope observation fails closed. [notBefore] is optional
/// because an ambulatory case need not belong to a hospital admission.
List<RecordedPatientWeight> recordedWeightsFromBundle(
  ClinicalBundle bundle, {
  required String clinicId,
  required String patientId,
  required String caseId,
  required DateTime now,
  DateTime? notBefore,
  String? patientName,
}) {
  final c = bundle.caseData;
  if (c.data['clinic_id'] != clinicId ||
      c.patientId != patientId ||
      c.id != caseId) {
    throw StateError('matching_clinic_patient_case_required');
  }
  final replaced = bundle.observations
      .map((r) => r['replaces_id'])
      .whereType<String>()
      .toSet();
  final weights = <RecordedPatientWeight>[];
  for (final row in bundle.observations.where(
    (r) => r['kind'] == 'weight' && !replaced.contains(r['id']),
  )) {
    if (row['clinic_id'] != clinicId ||
        row['case_id'] != caseId ||
        row['unit'] != 'kg') {
      throw StateError('matching_weight_required');
    }
    final at = recordedWeightInstant(row['observed_at'] as String);
    if (at.isAfter(now) || (notBefore != null && at.isBefore(notBefore))) {
      continue;
    }
    weights.add(RecordedPatientWeight(
      id: row['id'] as String,
      clinicId: clinicId,
      patientId: patientId,
      patientName: patientName ?? c.patientName,
      caseId: caseId,
      kg: row['value'] as String,
      observedAt: at,
      performedBy: row['performed_by'] as String,
      recordedBy: row['recorded_by'] as String,
      recordedAt: recordedWeightInstant(row['created_at'] as String),
    ));
  }
  weights.sort((a, b) {
    final time = b.observedAt.compareTo(a.observedAt);
    return time != 0 ? time : b.recordedAt.compareTo(a.recordedAt);
  });
  return List.unmodifiable(weights);
}
