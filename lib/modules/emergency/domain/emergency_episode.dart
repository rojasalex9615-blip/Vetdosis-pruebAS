import 'emergency_event.dart';

class EmergencyEpisode {
  EmergencyEpisode({
    required this.id,
    required this.caseId,
    required this.species,
    List<EmergencyEvent> events = const [],
  }) : events = List.unmodifiable(
         [...events]..sort((a, b) {
           final observed = a.observedAt.compareTo(b.observedAt);
           if (observed != 0) return observed;
           final recorded = a.recordedAt.compareTo(b.recordedAt);
           return recorded != 0 ? recorded : a.id.compareTo(b.id);
         }),
       ) {
    if ([id, caseId, species].any((v) => v.trim().isEmpty)) {
      throw ArgumentError('Missing episode identity');
    }
    final ids = <String>{};
    for (final event in this.events) {
      if (event.caseId != caseId || event.episodeId != id ||
          !ids.add(event.id)) {
        throw ArgumentError('Invalid episode event');
      }
    }
  }

  final String id, caseId, species;
  final List<EmergencyEvent> events;

  EmergencyEpisode append(EmergencyEvent event) => EmergencyEpisode(
    id: id,
    caseId: caseId,
    species: species,
    events: [...events, event],
  );
}
