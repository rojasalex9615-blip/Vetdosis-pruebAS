import 'package:flutter/material.dart';
import '../domain/transfusion_record.dart';

class TransfusionScreen extends StatefulWidget {
  const TransfusionScreen({super.key, required this.patientName, required this.species});
  final String patientName, species;

  @override
  State<TransfusionScreen> createState() => _TransfusionScreenState();
}

class _TransfusionScreenState extends State<TransfusionScreen> {
  final product = TextEditingController();
  final type = TextEditingController();
  final donor = TextEditingController();
  final volume = TextEditingController();
  final notes = TextEditingController();
  final events = <Map<String, String>>[];
  static const labels = {
    TransfusionEventKind.compatibility: 'Prueba de compatibilidad',
    TransfusionEventKind.started: 'Inicio de administración',
    TransfusionEventKind.monitoring: 'Monitorización',
    TransfusionEventKind.paused: 'Pausa',
    TransfusionEventKind.resumed: 'Reanudación',
    TransfusionEventKind.suspectedReaction: 'Sospecha de reacción',
    TransfusionEventKind.ended: 'Finalización',
  };
  String? error;

  @override
  void dispose() {
    for (final controller in [product, type, donor, volume, notes]) {
      controller.dispose();
    }
    super.dispose();
  }

  void capture(TransfusionEventKind kind) {
    final raw = volume.text.trim();
    final ml = double.tryParse(raw.replaceAll(',', '.'));
    if (product.text.trim().isEmpty || type.text.trim().isEmpty) {
      setState(() => error = 'Identifica el producto y su tipo.');
      return;
    }
    if (raw.isNotEmpty && (ml == null || !ml.isFinite || ml < 0)) {
      setState(() => error = 'Introduce un volumen válido en mL.');
      return;
    }
    final now = DateTime.now().toUtc().toIso8601String();
    setState(() {
      events.add({
        'kind': kind.name,
        'label': labels[kind]!,
        'product_id': product.text.trim(),
        'product_type': type.text.trim(),
        'donor_reference': donor.text.trim(),
        'observed_at': now,
        'recorded_at': now,
        'notes': notes.text.trim(),
        if (ml != null) 'administered_ml': ml.toString(),
      });
      error = null;
      notes.clear();
      volume.clear();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Registro de transfusión')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(widget.patientName),
        Text(widget.species),
        const Text('Borrador temporal. No determina compatibilidad ni indica tratamiento.'),
        TextField(controller: product, readOnly: events.isNotEmpty,
          decoration: const InputDecoration(labelText: 'Identificador del producto o unidad')),
        TextField(controller: type, readOnly: events.isNotEmpty,
          decoration: const InputDecoration(labelText: 'Tipo de producto sanguíneo')),
        TextField(controller: donor, readOnly: events.isNotEmpty,
          decoration: const InputDecoration(labelText: 'Referencia de donante (opcional)')),
        TextField(controller: volume,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Volumen administrado acumulado (mL, opcional)')),
        TextField(controller: notes, maxLines: 3,
          decoration: const InputDecoration(labelText: 'Hallazgos, pruebas, intervención o reacción')),
        if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        for (final entry in labels.entries)
          OutlinedButton(onPressed: () => capture(entry.key), child: Text(entry.value)),
        const Text('Eventos capturados'),
        for (final event in events.reversed)
          ListTile(title: Text(event['label']!),
            subtitle: Text([event['observed_at']!, event['notes']!,
              if (event.containsKey('administered_ml')) '${event['administered_ml']} mL acumulados'].join(' · '))),
        FilledButton(
          onPressed: events.isEmpty ? null : () => Navigator.of(context).pop(
            events.map(Map<String, String>.of).toList()),
          child: const Text('Volver con registro temporal')),
      ],
    ),
  );
}
