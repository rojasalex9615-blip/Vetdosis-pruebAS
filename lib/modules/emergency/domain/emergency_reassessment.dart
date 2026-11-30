import 'emergency_event.dart';
import 'emergency_measurement.dart';

class EmergencyReassessment {
  EmergencyReassessment({
    required this.intervention,
    required this.reassessment,
    required Iterable<EmergencyMeasurement> measurements,
  }) : measurements = List.unmodifiable(measurements) {
    if (intervention.kind != EmergencyEventKind.intervention ||
        reassessment.kind != EmergencyEventKind.reassessment ||
        intervention.caseId != reassessment.caseId ||
        intervention.episodeId != reassessment.episodeId ||
        reassessment.observedAt.isBefore(intervention.observedAt)) {
      throw ArgumentError('Invalid reassessment relationship');
    }
    final ids = {
      ...intervention.observationIds,
      ...reassessment.observationIds,
    };
    if (this.measurements.any((m) =>
        m.caseId != intervention.caseId ||
        !ids.contains(m.observationId) ||
        m.observedAt.isAfter(reassessment.observedAt))) {
      throw ArgumentError('Invalid reassessment observation');
    }
  }

  final EmergencyEvent intervention, reassessment;
  final List<EmergencyMeasurement> measurements;

  List<EmergencyMeasurement> before(EmergencyMeasurement reference) =>
      emergencyTrend(reference, measurements.where((m) =>
          m.observedAt.isBefore(intervention.observedAt)));

  List<EmergencyMeasurement> after(EmergencyMeasurement reference) =>
      emergencyTrend(reference, measurements.where((m) =>
          m.observedAt.isAfter(intervention.observedAt)));

  List<EmergencyMeasurement> simultaneous(EmergencyMeasurement reference) =>
      emergencyTrend(reference, measurements.where((m) =>
          m.observedAt.isAtSameMomentAs(intervention.observedAt)));
}
