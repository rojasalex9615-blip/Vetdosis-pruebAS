enum EmergencyEventKind { intake, assessment, intervention, reassessment, disposition }

/// Local draft only. Server must authenticate author and assign recordedAt.
class EmergencyEvent {
  EmergencyEvent({
    required this.id,
    required this.caseId,
    required this.episodeId,
    required this.kind,
    required DateTime observedAt,
    required DateTime recordedAt,
    required this.authorId,
    required this.notes,
    this.scaleId,
    this.scaleCode,
    List<String> observationIds = const [],
  }) : observedAt = observedAt.toUtc(),
       recordedAt = recordedAt.toUtc(),
       observationIds = List.unmodifiable(observationIds) {
    if ([id, caseId, episodeId, authorId].any((v) => v.trim().isEmpty)) {
      throw ArgumentError('Missing event identity');
    }
    if (this.observedAt.isAfter(this.recordedAt)) {
      throw ArgumentError('Observation after capture');
    }
    if ((scaleId == null) != (scaleCode == null) ||
        scaleId?.trim().isEmpty == true ||
        scaleCode?.trim().isEmpty == true) {
      throw ArgumentError('Scale and code must be paired');
    }
    if (this.observationIds.any((v) => v.trim().isEmpty) ||
        this.observationIds.toSet().length != this.observationIds.length) {
      throw ArgumentError('Invalid observation references');
    }
  }

  final String id, caseId, episodeId, authorId, notes;
  final EmergencyEventKind kind;
  final DateTime observedAt, recordedAt;
  final String? scaleId, scaleCode;
  final List<String> observationIds;
}
