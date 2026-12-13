class RegisteredFarm {
  const RegisteredFarm(
    this.id,
    this.name, {
    this.identifier = '',
    this.location = '',
  });
  final String id, name, identifier, location;
}

/// Scoped to the authenticated veterinarian and the selected workspace.
abstract interface class FarmRegistry {
  Future<List<RegisteredFarm>> farms(
    String clinic,
    String user,
    String species,
  );
  Future<String> createFarm(
    String clinic,
    String species,
    Map<String, String> data,
    String operation,
  );
  Future<void> assignBatch(String clinic, String batch, String farm);
}
