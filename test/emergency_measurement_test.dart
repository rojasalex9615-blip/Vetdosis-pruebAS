import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/domain/emergency_measurement.dart';

void main() {
  EmergencyMeasurement point(String id, int minute, {
    String caseId = 'case',
    String unit = 'mmHg',
    String method = 'Doppler',
    String context = 'awake',
    double value = 90,
  }) => EmergencyMeasurement(
    observationId: id, caseId: caseId, parameter: 'PAS',
    unit: unit, method: method, context: context, value: value,
    observedAt: DateTime.utc(2026, 11, 30, 10, minute),
  );

  test('trend isolates case, unit, method and context', () {
    final first = point('a', 1);
    final result = emergencyTrend(first, [
      point('b', 2), first, first,
      point('c', 3, caseId: 'other'),
      point('d', 3, unit: 'kPa'),
      point('e', 3, method: 'oscillometric'),
      point('f', 3, context: 'anesthesia'),
    ]);
    expect(result.map((m) => m.observationId), ['a', 'b']);
  });

  test('rejects nonfinite readings', () {
    expect(() => point('a', 1, value: double.nan), throwsArgumentError);
  });
}
