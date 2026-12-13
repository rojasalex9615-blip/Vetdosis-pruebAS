import '../../doses/domain/catalog.dart';
import '../../doses/domain/quantity.dart';
import 'patient_models.dart';

/// A dated weight from the patient timeline, not a case observation.
/// No clock time, performer or clinical validation is inferred.
class RegistryDoseWeight {
  const RegistryDoseWeight._(this.patient, this.event, this.kg, this.date);

  final VetPatient patient;
  final PatientEvent event;
  final String kg, date;

  bool sameMeasurement(RegistryDoseWeight other) =>
      patient.id == other.patient.id &&
      patient.clinicId == other.patient.clinicId &&
      patient.species == other.patient.species &&
      event.id == other.event.id &&
      event.createdBy == other.event.createdBy &&
      event.createdAt == other.event.createdAt &&
      kg == other.kg &&
      date == other.date;

  bool matchesSpecies(String species) =>
      _speciesKey(species).isNotEmpty &&
      _speciesKey(species) == _speciesKey(patient.species);

  static String _speciesKey(String value) {
    final species = normalizeDoseSearch(value).trim();
    return switch (species) {
      'perro' || 'perros' || 'canino' || 'caninos' => 'canino',
      'gato' || 'gatos' || 'felino' || 'felinos' => 'felino',
      'conejo' || 'conejos' => 'conejo',
      'equino' || 'equinos' || 'caballo' || 'caballos' => 'equino',
      'cerdo' || 'cerdos' || 'porcino' || 'porcinos' => 'porcino',
      'bovino' || 'bovinos' => 'bovino',
      _ => species,
    };
  }

  static RegistryDoseWeight? latest(
    VetPatient patient,
    Iterable<PatientEvent> events, {
    required DateTime today,
  }) {
    final day = DateTime(today.year, today.month, today.day);
    RegistryDoseWeight? last;
    var ambiguous = false;
    for (final event in events) {
      if (event.kind != EventKind.weight ||
          event.id.trim().isEmpty ||
          event.createdBy.trim().isEmpty) {
        continue;
      }
      final kg = event.data['kg'];
      final date = event.data['date'];
      if (kg is! String || date is! String) continue;
      // The existing weight event schema explicitly stores kilograms in 'kg'.
      // Reject contradictory explicit units if an imported record carries one.
      if (event.data['unit'] != null && event.data['unit'] != 'kg') continue;
      try {
        calendarDate(date);
        if (DateTime.parse(date).isAfter(day) || !Quantity.parse(kg).positive) {
          continue;
        }
        final previous = last;
        if (previous == null ||
            date.compareTo(previous.date) > 0 ||
            (date == previous.date &&
                event.createdAt.isAfter(previous.event.createdAt))) {
          ambiguous = false;
          last = RegistryDoseWeight._(
            patient,
            event,
            kg.trim().replaceAll(',', '.'),
            date,
          );
        } else if (date == previous.date &&
            event.createdAt == previous.event.createdAt &&
            event.id != previous.event.id) {
          ambiguous = true;
        }
      } on FormatException {
        continue;
      }
    }
    return ambiguous ? null : last;
  }
}
