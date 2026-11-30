import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/domain/emergency_event.dart';
import 'package:vetdosis_pro/modules/emergency/domain/emergency_measurement.dart';
import 'package:vetdosis_pro/modules/emergency/domain/emergency_reassessment.dart';

void main() {
  final start = DateTime.utc(2026, 11, 30, 10);
  EmergencyEvent event(EmergencyEventKind kind, int minute, {
    String episode = 'episode',
  }) => EmergencyEvent(
    id: kind.name, caseId: 'case', episodeId: episode, kind: kind,
    observedAt: start.add(Duration(minutes: minute)),
    recordedAt: start.add(const Duration(minutes: 30)),
    authorId: 'author', notes: '',
    observationIds: kind == EmergencyEventKind.intervention
        ? ['before', 'same'] : ['after'],
  );

  EmergencyMeasurement point(String id, int minute, {
    String caseId = 'case',
  }) => EmergencyMeasurement(
    observationId: id, caseId: caseId, parameter: 'PAS',
    unit: 'mmHg', method: 'Doppler', value: 90,
    observedAt: start.add(Duration(minutes: minute)),
  );

  test('separates before, simultaneous and after without causal inference', () {
    final before = point('before', 1);
    final value = EmergencyReassessment(
      intervention: event(EmergencyEventKind.intervention, 5),
      reassessment: event(EmergencyEventKind.reassessment, 10),
      measurements: [point('after', 9), point('same', 5), before],
    );
    expect(value.before(before).single.observationId, 'before');
    expect(value.simultaneous(before).single.observationId, 'same');
    expect(value.after(before).single.observationId, 'after');
  });

  test('rejects unrelated episode, unlinked observation and future reading', () {
    final intervention = event(EmergencyEventKind.intervention, 5);
    final reassessment = event(EmergencyEventKind.reassessment, 10);
    expect(() => EmergencyReassessment(
      intervention: intervention,
      reassessment: event(EmergencyEventKind.reassessment, 10, episode: 'other'),
      measurements: [],
    ), throwsArgumentError);
    for (final measurement in [
      point('unlinked', 2), point('after', 11),
      point('after', 9, caseId: 'other'),
    ]) {
      expect(() => EmergencyReassessment(
        intervention: intervention, reassessment: reassessment,
        measurements: [measurement],
      ), throwsArgumentError);
    }
  });
}
