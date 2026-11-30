import 'package:flutter/material.dart';

/// Local working draft. No automatic drug recommendations or clinical targets.
class AnesthesiaScreen extends StatefulWidget {
  const AnesthesiaScreen({super.key, this.openTool});

  final void Function(BuildContext, String, String)? openTool;

  @override
  State<AnesthesiaScreen> createState() => _AnesthesiaScreenState();
}

class _AnesthesiaScreenState extends State<AnesthesiaScreen> {
  static const sections = <String, List<String>>{
    'Evaluación preanestésica': [
      'Paciente / identificación', 'Especie', 'Peso (kg)',
      'Antecedentes y exploración', 'Ayuno', 'Clasificación ASA (criterio MVZ)',
    ],
    'Plan anestésico y analgesia': [
      'Procedimiento', 'Premedicación', 'Inducción', 'Mantenimiento',
      'Analgesia', 'Reversión y contingencias',
    ],
    'Monitorización': [
      'Frecuencia cardiaca', 'Frecuencia respiratoria', 'SpO₂ (%)',
      'EtCO₂ (mmHg)', 'Presión arterial (mmHg)', 'Temperatura (°C)',
      'Observaciones y hora de medición',
    ],
    'Recuperación': [
      'Hora de fin', 'Estado de consciencia', 'Ventilación y oxigenación',
      'Dolor y analgesia', 'Incidencias', 'Criterios de alta del MVZ',
    ],
  };
  final controllers = <String, TextEditingController>{};
  int selected = 0;

  @override
  void initState() {
    super.initState();
    for (final fields in sections.values) {
      for (final field in fields) {
        controllers[field] = TextEditingController();
      }
    }
  }

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = sections.keys.elementAt(selected);
    return Scaffold(
      appBar: AppBar(title: const Text('Anestesia y analgesia')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Borrador local: los datos no se guardan al salir. '
              'Registra el criterio clínico del MVZ; no se generan pautas automáticas.'),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (index, name) in sections.keys.indexed)
                ChoiceChip(
                  label: Text(name),
                  selected: selected == index,
                  onSelected: (_) => setState(() => selected = index),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          if (widget.openTool != null)
            Wrap(
              spacing: 8,
              children: [
                for (final (id, label) in const [
                  ('dose', 'Dosis y volumen'),
                  ('cri', 'Infusión continua'),
                  ('fluids', 'Fluidoterapia'),
                  ('protocols', 'Protocolos'),
                  ('metabolic', 'Peso metabólico'),
                  ('withdrawals', 'Tiempos de retiro'),
                  ('fisiologia', 'Referencias fisiológicas'),
                  ('laboratorio', 'Referencias de laboratorio'),
                ])
                  OutlinedButton(
                    onPressed: () => widget.openTool!(context, id,
                        controllers['Especie']!.text.trim()),
                    child: Text(label),
                  ),
              ],
            ),
          for (final field in sections[title]!)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TextField(
                controller: controllers[field],
                decoration: InputDecoration(labelText: field,
                    border: const OutlineInputBorder()),
                maxLines: 2,
              ),
            ),
        ],
      ),
    );
  }
}
