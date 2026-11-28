import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_models.dart';
import 'package:vetdosis_pro/modules/patients/presentation/weight_chart.dart';

void main() {
  testWidgets(
    'weight curve accepts decimal commas and numeric legacy weights, excluding invalid values and dates',
    (t) async {
      PatientEvent weight(Object kg, Object date) => PatientEvent(
        id: '$kg-$date',
        kind: EventKind.weight,
        data: {'kg': kg, 'date': date},
        createdAt: DateTime.utc(2026, 11, 28),
        createdBy: 'synthetic',
      );
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WeightChart(
              events: [
                weight('2,5', '2026-11-27'),
                weight(3, '2026-11-28'),
                weight('Infinity', '2026-11-26'),
                weight('NaN', '2026-11-26'),
                weight('0', '2026-11-26'),
                weight('9', '2026-02-31'),
                weight('9', 123),
              ],
            ),
          ),
        ),
      );
      expect(find.text('27 nov 2026 · 2,5 kg'), findsOneWidget);
      expect(find.text('28 nov 2026 · 3 kg'), findsOneWidget);
      expect(find.textContaining('Infinity'), findsNothing);
      expect(find.textContaining('2026-02-31'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
