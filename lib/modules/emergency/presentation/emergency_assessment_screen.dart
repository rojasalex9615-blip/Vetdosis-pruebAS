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
      'Respuesta clínica'])
      key: TextEditingController(),
  };

  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void finish(String kind, Iterable<String> keys) {
    Navigator.of(context).pop(<String, Object>{
      'kind': kind,
      'observed_at': DateTime.now().toUtc().toIso8601String(),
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
        for (final entry in fields.entries)
          TextField(
            controller: entry.value,
            decoration: InputDecoration(labelText: entry.key),
            maxLines: 2,
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => finish('assessment', fields.keys),
          child: const Text('Continuar con evaluación'),
        ),
        OutlinedButton(
          onPressed: () => finish('intervention', ['Intervención', 'Respuesta clínica']),
          child: const Text('Continuar solo con intervención'),
        ),
      ],
    ),
  );
}
