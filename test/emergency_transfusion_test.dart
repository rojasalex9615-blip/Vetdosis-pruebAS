import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/domain/transfusion_record.dart';

void main() {
  final now = DateTime.utc(2026, 11, 30);
  TransfusionEvent event(String id, DateTime time, {double? ml}) =>
      TransfusionEvent(id: id, kind: TransfusionEventKind.monitoring,
          observedAt: time, recordedAt: now, authorId: 'mvz',
          administeredMl: ml);
  TransfusionRecord record(List<TransfusionEvent> events) =>
      TransfusionRecord(id: 't1', caseId: 'c1', species: 'canine',
          productId: 'unit1', productType: 'blood', events: events);
  test('sorts retrospective entries and preserves immutable history', () {
    final late = event('late', now);
    final early = event('early', now.subtract(const Duration(minutes: 5)));
    final input = [late, early];
    final result = record(input);
    input.clear();
    expect(result.events.map((e) => e.id), ['early', 'late']);
    expect(() => result.events.clear(), throwsUnsupportedError);
  });
  test('rejects duplicate event identifiers', () {
    expect(() => record([event('a', now), event('a', now)]),
        throwsArgumentError);
  });
  test('rejects invalid volumes and future observations', () {
    for (final ml in [-1.0, double.nan, double.infinity]) {
      expect(() => event('a', now, ml: ml), throwsArgumentError);
    }
    expect(() => event('a', now.add(const Duration(seconds: 1))),
        throwsArgumentError);
    expect(event('a', now, ml: 0).administeredMl, 0);
  });
}
