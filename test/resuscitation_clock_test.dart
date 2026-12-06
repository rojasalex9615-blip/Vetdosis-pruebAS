import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/resuscitation_screen.dart';
import 'package:vetdosis_pro/modules/emergency/domain/resuscitation_record.dart';

void main() {
  testWidgets('interrupted clock restores only measured time and resumes manually',
      (tester) async {
    final snapshots = <(int, bool)>[];
    await tester.pumpWidget(MaterialApp(home: ResuscitationScreen(
      elapsedMicroseconds: 12000000, clockInterrupted: true,
      onClockChanged: (elapsed, running) => snapshots.add((elapsed, running)),
    )));
    expect(find.text('00:12'), findsOneWidget);
    expect(find.textContaining('intervalo sin registro'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('00:12'), findsOneWidget);
    expect(snapshots, isEmpty);
    await tester.tap(find.text('Iniciar o continuar cronómetro'));
    await tester.pump();
    expect(snapshots.last.$2, isTrue);
    expect(snapshots.last.$1, greaterThanOrEqualTo(12000000));
    await tester.tap(find.text('Pausar cronómetro'));
    await tester.pump();
    expect(snapshots.last.$2, isFalse);
    expect(find.textContaining('intervalo sin registro'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('typed events round trip UTC, identities and stable ordering', () {
    final now = DateTime.parse('2026-12-04T12:00:00-06:00');
    ResuscitationEvent event(String id) => ResuscitationEvent(
      id: id, episodeId: 'episode', authorId: 'author',
      kind: ResuscitationEventKind.note, observedAt: now,
      recordedAt: now, notes: 'Sintético',
    );
    final restored = ResuscitationEvent.fromJson(event('b').toJson());
    expect(restored.observedAt.isUtc, isTrue);
    expect(restored.toJson(), event('b').toJson());
    final record = ResuscitationRecord(episodeId: 'episode', caseId: 'case',
      events: [restored, event('a')]);
    expect(record.events.map((e) => e.id), ['a', 'b']);
    expect(() => record.append(event('a')), throwsArgumentError);
  });
}
