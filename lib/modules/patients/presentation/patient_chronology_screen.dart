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
          for (final entry in entries) Card(child: _entryTile(entry)),
        ],
      ),
    );
  }

  Widget _entryTile(PatientChronologyEntry entry) {
    final date = '${entry.date.day}/${entry.date.month}/${entry.date.year}';
    final event = entry.event;
    if (event != null) {
      final recordedDate =
          event.kind == EventKind.preventive &&
          event.data['preventive_version'] == 1 &&
          event.data['date_precision'] != 'exact';
      return ExpansionTile(
        title: Text(
          event.data['record_type'] == 'clinical_history'
              ? 'Historia clínica'
              : event.kind.label,
        ),
        subtitle: Text(
          '$date · ${entry.source}'
          '${recordedDate ? ' · fecha de registro' : ''}'
          '${eventReason(event).isEmpty ? '' : ' · ${eventReason(event)}'}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final field in _visibleFields(event))
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('${field.$1}: ${field.$2}'),
            ),
          const SizedBox(height: 6),
          Text('Registrado por: ${event.createdBy}'),
          if (event.formDocumentId != null || event.clinicalCaseId != null)
            const Text(
              'Documento vinculado: consulta el caso clínico del expediente.',
            ),
        ],
      );
    }
    final row = entry.activity!;
    return ListTile(
      title: Text(row.kind.label),
      subtitle: Text(
        '$date · ${entry.source} · ${row.detail}'
        '${row.responsible.isEmpty ? '' : ' · ${row.responsible}'}',
      ),
      onTap:
          onOpenActivity == null ||
              canOpenActivity?.call(row.destination) != true
          ? null
          : () => onOpenActivity!(row.destination, patient.id),
    );
  }

  List<(String, String)> _visibleFields(PatientEvent event) {
    const labels = <String, String>{
      'reason': 'Motivo',
      'subjective': 'Subjetivo',
      'objective': 'Objetivo',
      'assessment': 'Valoración',
      'plan': 'Plan',
      'kg': 'Peso (kg)',
      'substance': 'Sustancia',
      'reaction': 'Reacción',
      'type': 'Tipo',
      'product': 'Producto',
      'procedure': 'Procedimiento',
      'notes': 'Notas',
    };
    return [
      for (final field in labels.entries)
        if ('${event.data[field.key] ?? ''}'.trim().isNotEmpty)
          (field.value, '${event.data[field.key]}'),
    ];
  }
}
