import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/domain/emergency_measurement.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/emergency_trend_screen.dart';

EmergencyMeasurement measurement(String id, double value, int minute,
    {String unit = 'lpm', String caseId = 'case-a', String method = 'ECG'}) =>
    EmergencyMeasurement(observationId: id, caseId: caseId,
      parameter: 'FC', unit: unit, method: method, value: value,
      observedAt: DateTime.utc(2026, 11, 30, 10, minute));

void main() {
  testWidgets('trend displays only comparable measurements in time order', (tester) async {
    final first = measurement('a', 120, 0);
    final last = measurement('b', 110, 15);
    await tester.pumpWidget(MaterialApp(home: EmergencyTrendScreen(
      reference: first, measurements: [
        last, measurement('c', 999, 5, caseId: 'case-b'),
        measurement('d', 888, 5, method: 'manual'),
        measurement('e', 777, 5, unit: 'Hz'), first, first,
      ],
    )));
    expect(find.text('120.0 lpm'), findsOneWidget);
    expect(find.text('110.0 lpm'), findsOneWidget);
    expect(find.text('999.0 lpm'), findsNothing);
    expect(find.text('888.0 lpm'), findsNothing);
    expect(find.text('777.0 Hz'), findsNothing);
    expect(tester.getTopLeft(find.text('120.0 lpm')).dy,
      lessThan(tester.getTopLeft(find.text('110.0 lpm')).dy));
  });
}
