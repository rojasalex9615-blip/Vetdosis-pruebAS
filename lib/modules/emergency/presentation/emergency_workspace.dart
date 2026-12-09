import 'dart:async';
import 'package:flutter/material.dart';
import '../../offline/data/clinical_draft_store.dart';
import '../../patients/presentation/patient_view_model.dart'
    show newOperationId;
import 'emergency_intake_screen.dart';
import 'emergency_assessment_screen.dart';
import 'resuscitation_screen.dart';
import '../domain/resuscitation_record.dart';
import 'transfusion_screen.dart';
import 'toxicology_screen.dart';

class EmergencyWorkspace extends StatefulWidget {
  const EmergencyWorkspace({
    super.key,
    required this.patientName,
    required this.species,
    this.reptile = false,
    this.openTool,
    this.saveEvent,
    this.history = const [],
    this.draftStore,
    this.draftScope,
    this.episodeId,
  });

  final String patientName, species;
  final ClinicalDraftStore? draftStore;
  final List<String>? draftScope;
  final String? episodeId;
  final bool reptile;
  final Future<void> Function(Map<String, Object> event)? saveEvent;
  final List<Map<String, dynamic>> history;
  final void Function(BuildContext context, String tool)? openTool;

  @override
  State<EmergencyWorkspace> createState() => _EmergencyWorkspaceState();
}

class _EmergencyWorkspaceState extends State<EmergencyWorkspace> {
  final drafts = <Map<String, Object>>[];

  Future<void> persistence = Future.value();
  bool recovering = true;
  bool localReady = false;
  bool localWriteSucceeded = false;
  bool localWriteFailed = false;
  static const syncedStatus =
      'Sincronizado con el expediente. No quedan eventos pendientes locales.';
  static const cleanupFailureStatus =
      'Confirmado en el expediente. No se pudo actualizar el borrador local; al reabrir podría aparecer de nuevo como pendiente.';
  String localStatus = '';
  final localStatusUpdates = ValueNotifier<String>('');
  int clockMicroseconds = 0;
  bool clockRunning = false;
  bool clockInterrupted = false;

  @override
  void initState() {
    super.initState();
    restore();
  }

  @override
  void dispose() {
    localStatusUpdates.dispose();
    super.dispose();
  }

  void updateLocalStatus(String value) {
    localStatus = value;
    if (mounted) localStatusUpdates.value = value;
  }

  Future<bool> saveLocalDraft() async {
    if (!localReady) {
      updateLocalStatus(
        'No se pudo preparar el almacenamiento cifrado. Conserva el registro y reintenta.',
      );
      return false;
    }
    persist();
    await persistence;
    return localWriteSucceeded;
  }

  Future<void> restore() async {
    try {
      final store = widget.draftStore;
      final scope = widget.draftScope;
      if (store != null && scope != null) {
        final snapshot = await store.load(scope);
        if (!mounted) return;
        if (snapshot != null && snapshot['episode_id'] == widget.episodeId) {
          clockMicroseconds = snapshot['clock_microseconds'] as int? ?? 0;
          if (clockMicroseconds < 0) {
            throw const FormatException('Invalid clock');
          }
          clockInterrupted =
              snapshot['clock_running'] == true ||
              snapshot['clock_interrupted'] == true;
          final restored = (snapshot['events'] as List)
              .map((row) => Map<String, Object>.from(row as Map))
              .toList();
          final records = restored.map((event) {
            final typed = ResuscitationEvent.fromJson(
              Map<String, dynamic>.from(event['fields'] as Map),
            );
            if (typed.authorId != scope.first ||
                (event['operation_id'] as String).trim().isEmpty) {
              throw const FormatException('Invalid draft identity');
            }
            return typed;
          });
          ResuscitationRecord(
            episodeId: widget.episodeId!,
            caseId: scope[3],
            events: records,
          );
          for (final row in restored) {
            final event = Map<String, Object>.from(row as Map);
            drafts.add(event);
            if (event['attempted'] == true) attempted.add(event);
          }
        }
        localReady = true;
        updateLocalStatus(
          snapshot == null
              ? 'Almacenamiento cifrado preparado'
              : 'Borrador cifrado recuperado',
        );
      }
    } catch (_) {
      updateLocalStatus('No se pudo recuperar el borrador cifrado');
    }
    if (mounted) setState(() => recovering = false);
  }

  void persist() {
    final store = widget.draftStore;
    final scope = widget.draftScope;
    if (store == null || scope == null || !localReady) return;
    final snapshot = <String, Object?>{
      'episode_id': widget.episodeId,
      'clock_microseconds': clockMicroseconds,
      'clock_running': clockRunning,
      'clock_interrupted': clockInterrupted,
      'events': drafts
          .where((event) => event['kind'] == 'rcp')
          .map(
            (event) => <String, Object>{
              ...event,
              'fields': Map<String, Object?>.from(event['fields'] as Map),
            },
          )
          .toList(),
    };
    final confirmedCleanup = drafts.isEmpty && confirmed.isNotEmpty;
    updateLocalStatus(
      confirmedCleanup
          ? 'Confirmado en el expediente. Actualizando el borrador local…'
          : 'Guardado local pendiente',
    );
    persistence = persistence.then((_) async {
      try {
        await store.save(scope, snapshot);
        localWriteSucceeded = true;
        localWriteFailed = false;
        if (mounted) {
          setState(
            () => updateLocalStatus(
              confirmedCleanup ? syncedStatus : 'Borrador cifrado guardado',
            ),
          );
        }
      } catch (_) {
        localWriteSucceeded = false;
        localWriteFailed = true;
        if (mounted) {
          setState(
            () => updateLocalStatus(
              confirmedCleanup
                  ? cleanupFailureStatus
                  : 'Error de guardado local. Conserva esta pantalla y reintenta.',
            ),
          );
        }
      }
    });
  }

  bool saving = false;
  bool confirmingDiscard = false;
  final attempted = Set<Map<String, Object>>.identity();
  final confirmed = <Map<String, Object>>[];

  Future<void> save() async {
    final callback = widget.saveEvent;
    if (callback == null || saving || recovering) return;
    setState(() => saving = true);
    try {
      while (drafts.isNotEmpty) {
        final event = drafts.first;
        attempted.add(event);
        event['attempted'] = true;
        persist();
        await persistence;
        if (event['kind'] == 'rcp' &&
            widget.draftStore != null &&
            (!localReady || !localWriteSucceeded)) {
          throw StateError(
            'Local recovery must be durable before transmission',
          );
        }
        await callback(event);
        if (!mounted) return;
        setState(() {
          attempted.remove(event);
          confirmed.add(event);
          drafts.removeAt(0);
          persist();
        });
      }
      // The last confirmed event enqueues local cleanup. Keep that write's
      // status from replacing the final remote confirmation after this returns.
      await persistence;
      if (mounted) {
        final cleanupFailed = widget.draftStore != null && !localWriteSucceeded;
        setState(
          () => updateLocalStatus(
            cleanupFailed ? cleanupFailureStatus : syncedStatus,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Guardado incompleto. Conserva los pendientes y reintenta.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> discardUnsent() async {
    if (saving ||
        confirmingDiscard ||
        !drafts.any((event) => !attempted.contains(event))) {
      return;
    }
    confirmingDiscard = true;
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Descartar borradores sin enviar'),
        content: const Text(
          'Se perderán los borradores que nunca se enviaron. Los registros con resultado de guardado incierto se conservarán para reintentar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    confirmingDiscard = false;
    if (!mounted || accepted != true) return;
    setState(() => drafts.removeWhere((event) => !attempted.contains(event)));
    persist();
  }

  Future<void> intake() async {
    final result = await Navigator.of(context).push<Map<String, String>>(
      MaterialPageRoute(
        builder: (_) => EmergencyIntakeScreen(
          patientName: widget.patientName,
          species: widget.species,
          reptile: widget.reptile,
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(
      () => drafts.add({
        'kind': 'intake',
        'observed_at': DateTime.now().toUtc().toIso8601String(),
        'fields': result,
      }),
    );
  }

  Future<void> assessment() async {
    final result = await Navigator.of(context).push<Map<String, Object>>(
      MaterialPageRoute(
        builder: (_) => EmergencyAssessmentScreen(species: widget.species),
      ),
    );
    if (!mounted || result == null) return;
    setState(() => drafts.add(result));
  }

  Future<void> resuscitation() async {
    await Navigator.of(context).push<List<Map<String, String>>>(
      MaterialPageRoute(
        builder: (_) => ResuscitationScreen(
          localStatus: localStatusUpdates,
          onSaveLocal: widget.draftStore == null ? null : saveLocalDraft,
          episodeId: widget.episodeId ?? 'local',
          caseId: widget.draftScope?[3] ?? 'local',
          authorId: widget.draftScope?.first ?? 'local',
          initialEvents: [...confirmed, ...drafts]
              .where((event) => event['kind'] == 'rcp')
              .map(
                (event) => ResuscitationEvent.fromJson(
                  Map<String, dynamic>.from(event['fields'] as Map),
                ),
              )
              .toList(),
          elapsedMicroseconds: clockMicroseconds,
          clockInterrupted: clockInterrupted || clockRunning,
          onClockChanged: (elapsed, running) {
            clockMicroseconds = elapsed;
            clockRunning = running;
            clockInterrupted = false;
            persist();
          },
          onCapture: (event) {
            if (!mounted) return;
            setState(
              () => drafts.add(<String, Object>{
                'kind': 'rcp',
                'operation_id': newOperationId(),
                'fields': <String, String>{...event},
              }),
            );
            persist();
          },
        ),
      ),
    );
  }

  Future<void> toxicology() async {
    final result = await Navigator.of(context).push<Map<String, Object>>(
      MaterialPageRoute(
        builder: (_) => ToxicologyScreen(species: widget.species),
      ),
    );
    if (!mounted || result == null) return;
    setState(() => drafts.add(result));
  }

  Future<void> transfusion() async {
    final result = await Navigator.of(context).push<List<Map<String, String>>>(
      MaterialPageRoute(
        builder: (_) => TransfusionScreen(
          patientName: widget.patientName,
          species: widget.species,
        ),
      ),
    );
    if (!mounted || result == null) return;
    setState(
      () => drafts.addAll(
        result.map(
          (event) => <String, Object>{'kind': 'transfusion', 'fields': event},
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: drafts.isEmpty && !saving && !recovering,
    child: Scaffold(
      appBar: AppBar(title: const Text('Urgencias y cuidados críticos')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (recovering) const LinearProgressIndicator(),
          if (localStatus.isNotEmpty) Text(localStatus),
          if (localWriteFailed)
            TextButton(
              onPressed: persist,
              child: const Text('Reintentar guardado local'),
            ),
          Text(widget.patientName),
          Text(widget.species),
          Text(
            'Pendientes: ${drafts.length} · Confirmados en esta sesión: ${confirmed.length}',
          ),
          if (widget.saveEvent != null)
            FilledButton(
              onPressed: saving || drafts.isEmpty ? null : save,
              child: Text(saving ? 'Sincronizando…' : 'Sincronizar pendientes'),
            ),
          if (drafts.isNotEmpty)
            const Text('Guarda los pendientes antes de salir.'),
          if (drafts.any((event) => !attempted.contains(event)))
            OutlinedButton(
              onPressed: saving ? null : discardUnsent,
              child: const Text('Descartar borradores sin enviar'),
            ),
          if (drafts.any(attempted.contains))
            const Text(
              'Hay registros enviados sin confirmación. Reintenta antes de salir.',
            ),
          for (final row in widget.history)
            ListTile(
              title: Text(row['kind'].toString()),
              subtitle: Text('${row['observed_at']} · ${row['payload']}'),
            ),
          FilledButton(
            onPressed: saving ? null : intake,
            child: const Text('Ingreso y triaje'),
          ),
          FilledButton(
            onPressed: saving ? null : assessment,
            child: const Text('Evaluación e intervención'),
          ),
          FilledButton(
            onPressed: saving || recovering ? null : resuscitation,
            child: const Text('Registro de RCP'),
          ),
          FilledButton(
            onPressed: saving ? null : transfusion,
            child: const Text('Registro de transfusión'),
          ),
          FilledButton(
            onPressed: saving ? null : toxicology,
            child: const Text('Toxicología e intoxicaciones'),
          ),
          const SizedBox(height: 16),
          const Text('Herramientas compartidas'),
          for (final tool in const {
            'dose': 'Dosis',
            'cri': 'CRI',
            'fluids': 'Fluidoterapia',
            'fisiologia': 'Constantes fisiológicas',
            'laboratorio': 'Laboratorio',
          }.entries)
            OutlinedButton(
              onPressed: widget.openTool == null
                  ? null
                  : () => widget.openTool!(context, tool.key),
              child: Text(tool.value),
            ),
          const SizedBox(height: 16),
          const Text('Registros de esta sesión (orden de captura)'),
          for (final draft in [...confirmed, ...drafts])
            ListTile(
              title: Text(switch (draft['kind']) {
                'intake' => 'Ingreso',
                'intervention' => 'Intervención',
                'reassessment' => 'Reevaluación',
                'disposition' => 'Disposición y seguimiento',
                'rcp' => 'RCP',
                'transfusion' => 'Transfusión',
                'toxicology' => 'Toxicología',
                _ => 'Evaluación',
              }),
              subtitle: Text(
                (draft['fields'] as Map).entries
                    .where((e) => e.value.toString().isNotEmpty)
                    .map((e) => '${e.key}: ${e.value}')
                    .join('\n'),
              ),
            ),
        ],
      ),
    ),
  );
}
