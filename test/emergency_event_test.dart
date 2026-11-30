import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/domain/emergency_event.dart';

void main() {
  final time = DateTime.utc(2026, 11, 30);
  EmergencyEvent event({
    String caseId = 'case',
    DateTime? observed,
    String? scale,
    String? code,
    List<String> observations = const [],
  }) => EmergencyEvent(
    id: 'event',
    caseId: caseId,
    episodeId: 'episode',
    kind: EmergencyEventKind.assessment,
    observedAt: observed ?? time,
    recordedAt: time,
    authorId: 'author',
    notes: '',
    scaleId: scale,
    scaleCode: code,
    observationIds: observations,
  );

  test('permits incomplete assessment without assuming normality', () {
    final value = event();
    expect(value.scaleCode, isNull);
    expect(value.notes, isEmpty);
    expect(value.observedAt.isUtc, isTrue);
  });

  test('rejects missing case and future observation', () {
    expect(() => event(caseId: ''), throwsArgumentError);
    expect(() => event(observed: time.add(const Duration(seconds: 1))),
        throwsArgumentError);
  });

  test('requires explicit scale and code together', () {
    expect(() => event(scale: 'scale'), throwsArgumentError);
    expect(() => event(code: 'I'), throwsArgumentError);
    expect(event(scale: 'scale', code: 'I').scaleCode, 'I');
  });

  test('observation references are unique and immutable', () {
    final ids = ['weight'];
    final value = event(observations: ids);
    ids.add('temperature');
    expect(value.observationIds, ['weight']);
    expect(() => value.observationIds.add('other'), throwsUnsupportedError);
    expect(() => event(observations: ['weight', 'weight']), throwsArgumentError);
  });
}
