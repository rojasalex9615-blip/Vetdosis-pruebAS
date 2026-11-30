enum TransfusionEventKind { compatibility, started, monitoring, paused, resumed, suspectedReaction, ended }

class TransfusionEvent {
  TransfusionEvent({
    required this.id, required this.kind, required DateTime observedAt,
    required DateTime recordedAt, required this.authorId,
    this.notes = '', this.administeredMl,
  }) : observedAt = observedAt.toUtc(), recordedAt = recordedAt.toUtc() {
    if (id.trim().isEmpty || authorId.trim().isEmpty ||
        this.observedAt.isAfter(this.recordedAt) ||
        (administeredMl != null &&
          (!administeredMl!.isFinite || administeredMl! < 0))) {
      throw ArgumentError('Invalid transfusion event');
    }
  }
  final String id, authorId, notes;
  final TransfusionEventKind kind;
  final DateTime observedAt, recordedAt;
  final double? administeredMl;
}

class TransfusionRecord {
  TransfusionRecord({
    required this.id, required this.caseId, required this.species,
    required this.productId, required this.productType,
    this.donorReference, Iterable<TransfusionEvent> events = const [],
  }) : events = List.unmodifiable([...events]..sort((a,b) {
    final time = a.observedAt.compareTo(b.observedAt);
    if (time != 0) return time;
    final capture = a.recordedAt.compareTo(b.recordedAt);
    return capture != 0 ? capture : a.id.compareTo(b.id);
  })) {
    final ids = <String>{};
    if ([id, caseId, species, productId, productType].any((v) => v.trim().isEmpty) ||
        this.events.any((e) => !ids.add(e.id))) {
      throw ArgumentError('Invalid transfusion record');
    }
  }
  final String id, caseId, species, productId, productType;
  final String? donorReference;
  final List<TransfusionEvent> events;
}
