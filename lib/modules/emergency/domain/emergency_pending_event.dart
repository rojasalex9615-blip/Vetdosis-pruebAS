class EmergencyPendingEvent {
  EmergencyPendingEvent({
    required this.operationId,
    required this.kind,
    required DateTime observedAt,
    required Map<String, String> fields,
    this.attempted = false,
  }) : observedAt = observedAt.toUtc(),
       fields = Map.unmodifiable(fields) {
    if (operationId.trim().isEmpty || operationId.length > 200 ||
        !const {'intake', 'assessment', 'intervention', 'reassessment',
          'disposition', 'rcp', 'transfusion', 'toxicology'}.contains(kind)) {
      throw ArgumentError('Invalid pending emergency operation');
    }
  }

  final String operationId, kind;
  final DateTime observedAt;
  final Map<String, String> fields;
  final bool attempted;

  EmergencyPendingEvent markAttempted() => EmergencyPendingEvent(
    operationId: operationId, kind: kind, observedAt: observedAt,
    fields: fields, attempted: true,
  );

  Map<String, Object?> toJson() => {
    'operation_id': operationId,
    'kind': kind,
    'observed_at': observedAt.toIso8601String(),
    'fields': fields,
    'attempted': attempted,
  };

  factory EmergencyPendingEvent.fromJson(Map<String, Object?> json) =>
      EmergencyPendingEvent(
        operationId: json['operation_id'] as String,
        kind: json['kind'] as String,
        observedAt: DateTime.parse(json['observed_at'] as String),
        fields: Map<String, String>.from(json['fields'] as Map),
        attempted: json['attempted'] as bool,
      );
}
