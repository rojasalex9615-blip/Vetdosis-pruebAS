import 'package:flutter/material.dart';

/// Borrador de trabajo por etapas. No incorpora dosis ni protocolos sin cotejo.
class ProtocolStagesScreen extends StatefulWidget {
  const ProtocolStagesScreen({super.key});

  @override
  State<ProtocolStagesScreen> createState() => _ProtocolStagesScreenState();
}

class _ProtocolStagesScreenState extends State<ProtocolStagesScreen> {
  static const stages = [
    'Evaluación previa',
    'Premedicación',
    'Inducción',
    'Mantenimiento',
    'Analgesia',
    'Recuperación',
  ];
  late final notes = [for (final _ in stages) TextEditingController()];
  final reviewed = List<bool>.filled(stages.length, false);
  int selected = 0;

  @override
  void dispose() {
    for (final note in notes) {
      note.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Plan por etapas', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 8),
      const Text(
        'Escribe el plan indicado por el MVZ y revisa cada etapa. '
        'No hay pautas clínicas precargadas. Este borrador no se guarda al salir.',
      ),
      const SizedBox(height: 20),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (index, stage) in stages.indexed)
            ChoiceChip(
              label: Text(stage),
              selected: selected == index,
              avatar: reviewed[index]
                  ? const Icon(Icons.check, size: 16)
                  : null,
              onSelected: (_) => setState(() => selected = index),
            ),
        ],
      ),
      const SizedBox(height: 24),
      Text(stages[selected], style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 12),
      TextField(
        key: ValueKey('protocol-stage-$selected'),
        controller: notes[selected],
        minLines: 4,
        maxLines: 8,
        decoration: const InputDecoration(
          labelText: 'Indicaciones y observaciones del MVZ',
          border: OutlineInputBorder(),
        ),
        onChanged: (_) => setState(() => reviewed[selected] = false),
      ),
      const SizedBox(height: 12),
      CheckboxListTile(
        value: reviewed[selected],
        title: const Text('Etapa revisada por el MVZ'),
        onChanged: notes[selected].text.trim().isEmpty
            ? null
            : (value) => setState(() => reviewed[selected] = value ?? false),
      ),
      const SizedBox(height: 16),
      Text(
        '${reviewed.where((value) => value).length} de ${stages.length} etapas revisadas',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    ],
  );
}
