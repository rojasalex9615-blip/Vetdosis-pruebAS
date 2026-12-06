enum ResuscitationEventKind {
  arrestRecognized, compressionsStarted, compressionsPaused,
  ventilation, rhythmAssessment, medication, defibrillation,
  spontaneousCirculation, rearrest, resuscitationEnded, note,
}

class ResuscitationEvent {
  ResuscitationEvent({
    required this.id,
    required this.episodeId,
    required this.kind,
    required DateTime observedAt,
    required DateTime recordedAt,
    required this.authorId,
    this.notes = '',
  }) : observedAt = observedAt.toUtc(), recordedAt = recordedAt.toUtc() {
    if ([id, episodeId, authorId].any((v) => v.trim().isEmpty) ||
        this.observedAt.isAfter(this.recordedAt)) {
      throw ArgumentError('Invalid resuscitation event');
    }
  }

  factory ResuscitationEvent.fromJson(Map<String, dynamic> row) =>
      ResuscitationEvent(
        id: row['id'] as String,
        episodeId: row['episode_id'] as String,
        authorId: row['author_id'] as String,
        kind: ResuscitationEventKind.values.byName(row['kind'] as String),
        observedAt: DateTime.parse(row['observed_at'] as String),
        recordedAt: DateTime.parse(row['recorded_at'] as String),
        notes: row['notes'] as String? ?? '',
      );

  Map<String, String> toJson() => {
    'id': id, 'episode_id': episodeId, 'author_id': authorId,
    'kind': kind.name, 'observed_at': observedAt.toIso8601String(),
    'recorded_at': recordedAt.toIso8601String(), 'notes': notes,
  };

  final String id, episodeId, authorId, notes;
  final ResuscitationEventKind kind;
  final DateTime observedAt, recordedAt;
}

class ResuscitationRecord {
  ResuscitationRecord({
    required this.episodeId,
    required this.caseId,
    Iterable<ResuscitationEvent> events = const [],
  }) : events = List.unmodifiable([...events]..sort((a, b) {
    final time = a.observedAt.compareTo(b.observedAt);
    if (time != 0) return time;
    final capture = a.recordedAt.compareTo(b.recordedAt);
    return capture != 0 ? capture : a.id.compareTo(b.id);
  })) {
    final ids = <String>{};
    if (episodeId.trim().isEmpty || caseId.trim().isEmpty ||
        this.events.any((e) => e.episodeId != episodeId || !ids.add(e.id))) {
      throw ArgumentError('Invalid resuscitation record');
    }
  }

  final String episodeId, caseId;
  final List<ResuscitationEvent> events;

  ResuscitationRecord append(ResuscitationEvent event) =>
      ResuscitationRecord(episodeId: episodeId, caseId: caseId,
          events: [...events, event]);
}
