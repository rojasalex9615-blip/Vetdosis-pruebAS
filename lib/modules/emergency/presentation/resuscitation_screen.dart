import 'dart:async';
import 'package:flutter/material.dart';
import '../domain/resuscitation_record.dart';
import '../../patients/presentation/patient_view_model.dart' show newOperationId;

class ResuscitationScreen extends StatefulWidget {
  const ResuscitationScreen({
    super.key, this.onCapture, this.onClockChanged,
    this.initialEvents = const [], this.elapsedMicroseconds = 0,
    this.clockInterrupted = false, this.episodeId = 'local',
    this.caseId = 'local', this.authorId = 'local',
  }) : assert(elapsedMicroseconds >= 0);

  final void Function(Map<String, String> event)? onCapture;
  final void Function(int elapsedMicroseconds, bool running)? onClockChanged;
  final List<ResuscitationEvent> initialEvents;
  final int elapsedMicroseconds;
  final bool clockInterrupted;
  final String episodeId, caseId, authorId;

  @override
  State<ResuscitationScreen> createState() => _ResuscitationScreenState();
}

class _ResuscitationScreenState extends State<ResuscitationScreen> {
  final stopwatch = Stopwatch();
  late ResuscitationRecord record;
  late int baseMicroseconds;
  late bool interrupted;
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
    record = ResuscitationRecord(episodeId: widget.episodeId,
      caseId: widget.caseId, events: widget.initialEvents);
    baseMicroseconds = widget.elapsedMicroseconds;
    interrupted = widget.clockInterrupted;
    refresh = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && stopwatch.isRunning) {
        setState(() {});
        reportClock();
      }
    });
  }

  int get elapsedMicroseconds => baseMicroseconds + stopwatch.elapsedMicroseconds;

  void reportClock() =>
      widget.onClockChanged?.call(elapsedMicroseconds, stopwatch.isRunning);

  @override
  void dispose() {
    refresh?.cancel();
    if (stopwatch.isRunning) reportClock();
    stopwatch.stop();
    notes.dispose();
    super.dispose();
  }

  void capture(ResuscitationEventKind kind) {
    final now = DateTime.now().toUtc();
    final event = ResuscitationEvent(
      id: newOperationId(), episodeId: widget.episodeId,
      authorId: widget.authorId, kind: kind,
      observedAt: now, recordedAt: now, notes: notes.text.trim(),
    );
    setState(() {
      record = record.append(event);
      widget.onCapture?.call({...event.toJson(), 'label': labels[kind]!});
      notes.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final seconds = elapsedMicroseconds ~/ Duration.microsecondsPerSecond;
    final elapsed = '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(title: const Text('Registro de RCP')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Borrador local. Cronómetro manual, sin alarmas clínicas.'),
          if (interrupted) const Text(
            'Cronómetro recuperado en pausa. El intervalo sin registro queda sin determinar.'),
          Text(elapsed, style: Theme.of(context).textTheme.displayMedium),
          FilledButton(
            onPressed: () => setState(() {
              if (stopwatch.isRunning) {
                stopwatch.stop();
              } else {
                interrupted = false;
                stopwatch.start();
              }
              reportClock();
            }),
            child: Text(stopwatch.isRunning ? 'Pausar cronómetro' : 'Iniciar o continuar cronómetro'),
          ),
          TextField(controller: notes, decoration: const InputDecoration(
            labelText: 'Detalle opcional del siguiente evento',
          )),
          for (final entry in labels.entries)
            OutlinedButton(onPressed: () => capture(entry.key), child: Text(entry.value)),
          const Text('Eventos registrados'),
          for (final event in record.events.reversed)
            ListTile(
              title: Text(labels[event.kind]!),
              subtitle: Text('${event.observedAt.toIso8601String()} · ${event.notes}'),
            ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(record.events.map((event) => {...event.toJson(), 'label': labels[event.kind]!}).toList()),
            child: const Text('Volver con registro temporal'),
          ),
        ],
      ),
    );
  }
}
