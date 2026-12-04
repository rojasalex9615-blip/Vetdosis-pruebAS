import 'dart:async';
import 'package:flutter/material.dart';
import '../domain/resuscitation_record.dart';

class ResuscitationScreen extends StatefulWidget {
  const ResuscitationScreen({super.key, this.onCapture});

  final void Function(Map<String, String> event)? onCapture;

  @override
  State<ResuscitationScreen> createState() => _ResuscitationScreenState();
}

class _ResuscitationScreenState extends State<ResuscitationScreen> {
  final stopwatch = Stopwatch();
  final events = <Map<String, String>>[];
  Timer? refresh;
  final notes = TextEditingController();

  static const labels = {
    ResuscitationEventKind.arrestRecognized: 'Reconocimiento del paro',
    ResuscitationEventKind.compressionsStarted: 'Inicio o reanudación de compresiones',
    ResuscitationEventKind.compressionsPaused: 'Interrupción de compresiones',
    ResuscitationEventKind.ventilation: 'Ventilación',
    ResuscitationEventKind.rhythmAssessment: 'Evaluación del ritmo',
    ResuscitationEventKind.medication: 'Medicamento administrado',
    ResuscitationEventKind.defibrillation: 'Desfibrilación',
    ResuscitationEventKind.spontaneousCirculation: 'ROSC observado',
    ResuscitationEventKind.rearrest: 'Nuevo paro',
    ResuscitationEventKind.resuscitationEnded: 'Fin de RCP',
    ResuscitationEventKind.note: 'Nota',
  };

  @override
  void initState() {
    super.initState();
    refresh = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && stopwatch.isRunning) setState(() {});
    });
  }

  @override
  void dispose() {
    refresh?.cancel();
    stopwatch.stop();
    notes.dispose();
    super.dispose();
  }

  void capture(ResuscitationEventKind kind) {
    final now = DateTime.now().toUtc().toIso8601String();
    setState(() {
      final event = <String, String>{
        'kind': kind.name,
        'label': labels[kind]!,
        'observed_at': now,
        'recorded_at': now,
        'notes': notes.text.trim(),
      };
      events.add(event);
      widget.onCapture?.call(Map<String, String>.of(event));
      notes.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final seconds = stopwatch.elapsed.inSeconds;
    final elapsed = '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(title: const Text('Registro de RCP')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Borrador local. Cronómetro manual, sin alarmas clínicas.'),
          Text(elapsed, style: Theme.of(context).textTheme.displayMedium),
          FilledButton(
            onPressed: () => setState(() {
              if (stopwatch.isRunning) {
                stopwatch.stop();
              } else {
                stopwatch.start();
              }
            }),
            child: Text(stopwatch.isRunning ? 'Pausar cronómetro' : 'Iniciar o continuar cronómetro'),
          ),
          TextField(controller: notes, decoration: const InputDecoration(
            labelText: 'Detalle opcional del siguiente evento',
          )),
          for (final entry in labels.entries)
            OutlinedButton(onPressed: () => capture(entry.key), child: Text(entry.value)),
          const Text('Eventos registrados'),
          for (final event in events.reversed)
            ListTile(
              title: Text(event['label']!),
              subtitle: Text('${event['observed_at']} · ${event['notes']}'),
            ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(events.map(Map<String, String>.of).toList()),
            child: const Text('Volver con registro temporal'),
          ),
        ],
      ),
    );
  }
}
