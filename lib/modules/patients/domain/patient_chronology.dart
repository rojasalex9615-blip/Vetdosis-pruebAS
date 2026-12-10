import 'patient_activity.dart';
import 'patient_models.dart';
import 'patient_timeline.dart';

/// Una vista de fuentes existentes; no crea ni copia registros clínicos.
class PatientChronologyEntry {
  const PatientChronologyEntry.event(this.event) : activity = null, day = null;
  const PatientChronologyEntry.activity(this.activity, this.day) : event = null;

  final PatientEvent? event;
  final PatientActivity? activity;
  final String? day;

  DateTime get date => event == null
      ? (DateTime.tryParse('${day!}T${activity!.localTime}Z') ??
            DateTime.parse('${day!}T00:00:00Z'))
      : eventClinicalDate(event!);

  String get source =>
      event == null ? 'Actividad de hoy' : 'Expediente clínico';
}

List<PatientChronologyEntry> patientChronology({
  required List<PatientEvent> events,
  required String patientId,
  PatientActivitySnapshot? activity,
}) {
  final entries = <PatientChronologyEntry>[
    for (final event in events) PatientChronologyEntry.event(event),
    if (activity != null)
      for (final row in activity.forPatient(patientId))
        PatientChronologyEntry.activity(row, activity.day),
  ];
  entries.sort((a, b) => b.date.compareTo(a.date));
  return List.unmodifiable(entries);
}
