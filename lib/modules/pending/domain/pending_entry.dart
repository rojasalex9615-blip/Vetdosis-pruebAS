/// Read projection only. IDs refer to existing operations, never a second queue.
enum PendingState {
  local('Guardado local'),
  queued('Pendiente de sincronizar'),
  uncertain('Confirmación incierta'),
  conflict('Conflicto de versión'),
  blocked('Requiere revisión'),
  task('Tarea pendiente');

  const PendingState(this.label);
  final String label;
}

class PendingEntry {
  const PendingEntry({
    required this.id,
    required this.source,
    required this.title,
    required this.state,
    required this.detail,
    this.route,
    this.patientId,
    this.caseId,
    this.episodeId,
    this.stayId,
  });
  final String id, source, title, detail;
  final PendingState state;
  final String? route, patientId, caseId, episodeId, stayId;
}

class PendingSource {
  const PendingSource(this.label, this.load);
  final String label;
  final Future<List<PendingEntry>> Function() load;
}
