class EmergencyCaseContext {
  EmergencyCaseContext({
    required this.clinicId,
    required this.patientId,
    required this.caseId,
    required this.userId,
    required this.species,
  }) {
    if ([clinicId, patientId, caseId, userId, species]
        .any((value) => value.trim().isEmpty)) {
      throw ArgumentError('Incomplete emergency case context');
    }
  }

  final String clinicId, patientId, caseId, userId, species;

  bool matches(EmergencyCaseContext current) =>
      clinicId == current.clinicId &&
      patientId == current.patientId &&
      caseId == current.caseId &&
      userId == current.userId &&
      species == current.species;
}
