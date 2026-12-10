import 'package:flutter/material.dart';

import '../domain/patient_activity.dart';
import '../domain/patient_chronology.dart';
import '../domain/patient_models.dart';
import '../domain/patient_timeline.dart';

class PatientChronologyScreen extends StatelessWidget {
  const PatientChronologyScreen({
    super.key,
    required this.patient,
    required this.events,
    this.activity,
    this.canOpenActivity,
    this.onOpenActivity,
  });

  final VetPatient patient;
  final List<PatientEvent> events;
  final PatientActivitySnapshot? activity;
  final bool Function(String)? canOpenActivity;
  final Future<void> Function(String, String)? onOpenActivity;

  @override
  Widget build(BuildContext context) {
    final entries = patientChronology(
      events: events,
      patientId: patient.id,
      activity: activity,
    );
    return Scaffold(
      appBar: AppBar(title: Text('Cronología · ${patient.name}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Eventos del expediente y actividad autorizada del día. '
            'La actividad diaria no sustituye el historial de citas, '
            'hospitalización ni sus documentos.',
          ),
          if (activity == null)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('Actividad diaria no disponible en esta vista.'),
            ),
          if (entries.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 20),
              child: Text('Sin registros disponibles para este paciente.'),
            ),
          for (final entry in entries)
            Card(
              child: ListTile(
                title: Text(
                  entry.event?.kind.label ?? entry.activity!.kind.label,
                ),
                subtitle: Text(
                  '${entry.date.day}/${entry.date.month}/${entry.date.year} · '
                  '${entry.source}'
                  '${entry.event == null || eventReason(entry.event!).isEmpty ? '' : ' · ${eventReason(entry.event!)}'}'
                  '${entry.activity == null ? '' : ' · ${entry.activity!.detail}'}',
                ),
                onTap:
                    entry.activity == null ||
                        onOpenActivity == null ||
                        canOpenActivity?.call(entry.activity!.destination) !=
                            true
                    ? null
                    : () => onOpenActivity!(
                        entry.activity!.destination,
                        patient.id,
                      ),
              ),
            ),
        ],
      ),
    );
  }
}
