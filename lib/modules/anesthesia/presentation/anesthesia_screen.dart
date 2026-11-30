import 'package:flutter/material.dart';
import '../domain/anesthesia_record.dart';

/// Local working draft. No automatic drug recommendations or clinical targets.
class AnesthesiaScreen extends StatefulWidget {
  const AnesthesiaScreen({super.key, this.openTool, this.saveRecord,
    this.patientName, this.species, this.weight, this.initialRecord});

  final AnesthesiaRecord? initialRecord;

  final Future<void> Function(String notes)? saveRecord;
  final String? patientName, species, weight;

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
    'Equipamiento y vía aérea': [
      'Circuito anestésico', 'Comprobación de fugas', 'Fuente de oxígeno',
      'Tubo endotraqueal / dispositivo', 'Modo ventilatorio',
      'Volumen corriente (mL)', 'PEEP (cmH₂O)', 'Relación I:E',
      'Presión inspiratoria (cmH₂O)', 'Observaciones de equipo',
    ],
    'Monitorización': [
      'Frecuencia cardiaca', 'Frecuencia respiratoria', 'SpO₂ (%)',
      'EtCO₂ (mmHg)', 'Presión arterial (mmHg)', 'Temperatura (°C)',
      'Observaciones y hora de medición',
    ],
    'Complicaciones': [
      'Incidencia y hora', 'Hallazgos clínicos', 'Intervenciones realizadas',
      'Respuesta y reevaluación',
    ],
    'Recuperación': [
      'Hora de fin', 'Estado de consciencia', 'Ventilación y oxigenación',
      'Dolor y analgesia', 'Incidencias', 'Criterios de alta del MVZ',
    ],
  };
  final controllers = <String, TextEditingController>{};
  int selected = 0;
  bool saving = false;
  AnesthesiaRecord snapshot() => AnesthesiaRecord(
    fields: {for (final entry in controllers.entries) entry.key: entry.value.text},
    readings: readings,
  );
  Future<void> save() async {
    if (saving || widget.saveRecord == null) return;
    setState(() => saving = true);
    try {
      final notes = StringBuffer('Registro anestésico\n');
      for (final section in sections.entries) {
        notes.writeln(section.key);
        for (final field in section.value) {
          final value = controllers[field]!.text.trim();
          if (value.isNotEmpty) notes.writeln('$field: $value');
        }
      }
      for (final (time, values) in readings) {
        notes.writeln(time.toUtc().toIso8601String());
        for (final entry in values.entries) {
          notes.writeln('${entry.key}: ${entry.value}');
        }
      }
      await widget.saveRecord!(notes.toString());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo guardar. Conserva el registro y reintenta.')));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }
  final readings = <(DateTime, Map<String, String>)>[];

  void recordReading() {
    final values = <String, String>{
      for (final field in sections['Monitorización']!)
        if (controllers[field]!.text.trim().isNotEmpty)
          field: controllers[field]!.text.trim(),
    };
    if (values.isEmpty) return;
    setState(() {
      readings.add((DateTime.now(), values));
      for (final field in sections['Monitorización']!) {
        controllers[field]!.clear();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    for (final fields in sections.values) {
      for (final field in fields) {
        controllers[field] = TextEditingController();
      }
    }
    controllers['Paciente / identificación']!.text = widget.patientName ?? '';
    controllers['Especie']!.text = widget.species ?? '';
    controllers['Peso (kg)']!.text = widget.weight ?? '';
    final initial = widget.initialRecord;
    if (initial != null) {
      for (final entry in initial.fields.entries) {
        controllers[entry.key]?.text = entry.value;
      }
      readings.addAll(initial.readings);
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
          Text(widget.saveRecord == null
              ? 'Borrador local: los datos no se guardan al salir.'
              : 'Registro vinculado al expediente. Guarda antes de salir.'),
          if (widget.saveRecord != null)
            FilledButton(onPressed: saving ? null : save,
              child: const Text('Guardar en expediente')),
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
                readOnly: widget.patientName != null &&
                    (field == 'Paciente / identificación' || field == 'Especie'),
                decoration: InputDecoration(labelText: field,
                    border: const OutlineInputBorder()),
                maxLines: 2,
              ),
            ),
          if (title == 'Monitorización') ...[
            const SizedBox(height: 12),
            FilledButton(onPressed: recordReading,
              child: const Text('Registrar medición')),
            for (final (time, values) in readings.reversed)
              Card(child: ListTile(
                title: Text(time.toLocal().toString().split('.').first),
                subtitle: Text(values.entries.map((e) => '${e.key}: ${e.value}').join('\n')),
              )),
          ],
        ],
      ),
    );
  }
}
