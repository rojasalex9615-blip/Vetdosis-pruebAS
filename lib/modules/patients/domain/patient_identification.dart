const patientIdentificationFields = <String, (String, int)>{
  'registry_reference': ('Folio del registro, si ya lo tienes', 120),
  'microchip': ('Número de microchip', 120),
  'tag_reference': ('Número de placa', 120),
  'other_id': ('Otra identificación (por ejemplo, collar con número)', 120),
  'coat_color': ('Color', 120),
  'distinguishing_marks': ('Señas particulares', 350),
};

abstract interface class PatientIdentificationRepository {
  Future<({int version, Map<String, String> fields})> readIdentification(
    String clinic,
    String patient,
  );
  Future<void> saveIdentification(
    String clinic,
    String patient,
    Map<String, String> fields,
    int expectedVersion,
  );
}
