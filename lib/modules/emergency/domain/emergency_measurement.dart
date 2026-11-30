/// Links a monitoring event to an existing clinical observation.
/// The repository must verify case ownership and observation provenance.
class EmergencyMeasurement {
  EmergencyMeasurement({
    required this.observationId,
    required this.caseId,
    required this.parameter,
    required this.unit,
    required this.method,
    required this.value,
    required DateTime observedAt,
    this.context = '',
  }) : observedAt = observedAt.toUtc() {
    if ([observationId, caseId, parameter, unit, method]
        .any((v) => v.trim().isEmpty) || !value.isFinite) {
      throw ArgumentError('Invalid measurement');
    }
  }

  final String observationId, caseId, parameter, unit, method, context;
  final double value;
  final DateTime observedAt;

  bool comparableTo(EmergencyMeasurement other) =>
      caseId == other.caseId &&
      parameter == other.parameter &&
      unit == other.unit &&
      method == other.method &&
      context == other.context;
}

List<EmergencyMeasurement> emergencyTrend(
  EmergencyMeasurement reference,
  Iterable<EmergencyMeasurement> measurements,
) {
  final seen = <String>{};
  final result = measurements
      .where((m) => reference.comparableTo(m) && seen.add(m.observationId))
      .toList()
    ..sort((a, b) => a.observedAt.compareTo(b.observedAt));
  return List.unmodifiable(result);
}
