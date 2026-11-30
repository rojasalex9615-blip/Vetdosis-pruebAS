import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/domain/emergency_episode.dart';
import 'package:vetdosis_pro/modules/emergency/domain/emergency_event.dart';

void main() {
  final time = DateTime.utc(2026, 11, 30, 12);
  EmergencyEvent event(String id, EmergencyEventKind kind, int minute,
      {String caseId = 'case'}) => EmergencyEvent(
    id: id,
    caseId: caseId,
    episodeId: 'episode',
    kind: kind,
    observedAt: time.add(Duration(minutes: minute)),
    recordedAt: time.add(const Duration(minutes: 20)),
    authorId: 'author',
    notes: '',
  );

  EmergencyEpisode episode() => EmergencyEpisode(
    id: 'episode', caseId: 'case', species: 'rabbit',
  );

  test('intervention can precede completion of intake form', () {
    final first = episode().append(
      event('intervention', EmergencyEventKind.intervention, 5),
    );
    final next = first.append(event('intake', EmergencyEventKind.intake, 0));
    expect(first.events.length, 1);
    expect(next.events.map((e) => e.id), ['intake', 'intervention']);
  });

  test('rejects cross-case and duplicate events', () {
    final value = event('one', EmergencyEventKind.assessment, 0);
    expect(() => episode().append(
      event('other', EmergencyEventKind.assessment, 0, caseId: 'other'),
    ), throwsArgumentError);
    expect(() => episode().append(value).append(value), throwsArgumentError);
  });
}
