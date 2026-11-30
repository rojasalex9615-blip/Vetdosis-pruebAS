import 'package:flutter/material.dart';

class EmergencyAssessmentScreen extends StatefulWidget {
  const EmergencyAssessmentScreen({super.key, required this.species});
  final String species;

  @override
  State<EmergencyAssessmentScreen> createState() =>
      _EmergencyAssessmentScreenState();
}

class _EmergencyAssessmentScreenState extends State<EmergencyAssessmentScreen> {
  final fields = <String, TextEditingController>{
    for (final key in ['Vía aérea', 'Respiración', 'Circulación',
      'Estado neurológico', 'Exposición y ambiente', 'Intervención',
      'Respuesta clínica', 'Destino del paciente', 'Plan de seguimiento'])
      key: TextEditingController(),
  };

  DateTime? observedAt;

  Future<void> chooseTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context, initialDate: observedAt ?? now,
      firstDate: DateTime(2000), lastDate: now,
    );
    if (!mounted || date == null) return;
    final time = await showTimePicker(
      context: context, initialTime: TimeOfDay.fromDateTime(observedAt ?? now),
    );
    if (!mounted || time == null) return;
    final selected = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (selected.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La actuación no puede estar en el futuro')),
      );
      return;
    }
    setState(() => observedAt = selected);
  }

  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void finish(String kind, Iterable<String> keys) {
    if (!keys.any((key) => fields[key]!.text.trim().isNotEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Registra al menos un hallazgo o actuación.')));
      return;
    }
    final capturedAt = DateTime.now();
    Navigator.of(context).pop(<String, Object>{
      'kind': kind,
      'observed_at': (observedAt ?? capturedAt).toUtc().toIso8601String(),
      'recorded_at': capturedAt.toUtc().toIso8601String(),
      'fields': <String, String>{
        for (final key in keys)
          if (fields[key]!.text.trim().isNotEmpty)
            key: fields[key]!.text.trim(),
      },
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Evaluación y estabilización')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(widget.species),
        const Text('Borrador local. Campos vacíos: no registrados.'),
        const Text('Registro descriptivo; no determina tratamiento ni prioridad.'),
        TextButton(
          onPressed: chooseTime,
          child: Text(observedAt == null ? 'Elegir hora de actuación' : observedAt!.toLocal().toString()),
        ),
        for (final entry in fields.entries)
          TextField(
            controller: entry.value,
            decoration: InputDecoration(labelText: entry.key),
            maxLines: 2,
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => finish('assessment', fields.keys.where((key) => key != 'Destino del paciente' && key != 'Plan de seguimiento')),
          child: const Text('Continuar con evaluación'),
        ),
        OutlinedButton(
          onPressed: () => finish('intervention', ['Intervención', 'Respuesta clínica']),
          child: const Text('Continuar solo con intervención'),
        ),
        OutlinedButton(
          onPressed: () => finish('reassessment', ['Vía aérea', 'Respiración', 'Circulación', 'Estado neurológico', 'Exposición y ambiente', 'Respuesta clínica']),
          child: const Text('Registrar reevaluación'),
        ),
        OutlinedButton(
          onPressed: () => finish('disposition', ['Destino del paciente', 'Plan de seguimiento']),
          child: const Text('Registrar disposición y seguimiento'),
        ),
      ],
    ),
  );
}
