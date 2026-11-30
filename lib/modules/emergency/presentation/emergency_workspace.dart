import 'package:flutter/material.dart';
import 'emergency_intake_screen.dart';
import 'emergency_assessment_screen.dart';
import 'resuscitation_screen.dart';
import 'transfusion_screen.dart';
import 'toxicology_screen.dart';
import '../data/toxicology_catalog_loader.dart';
import '../domain/toxicology_catalog.dart';

class EmergencyWorkspace extends StatefulWidget {
  const EmergencyWorkspace({
    super.key,
    required this.patientName,
    required this.species,
    this.reptile = false,
    this.openTool,
    this.saveEvent,
    this.history = const [],
  });

  final String patientName, species;
  final bool reptile;
  final Future<void> Function(Map<String, Object> event)? saveEvent;
  final List<Map<String, dynamic>> history;
  final void Function(BuildContext context, String tool)? openTool;

  @override
  State<EmergencyWorkspace> createState() => _EmergencyWorkspaceState();
}

class _EmergencyWorkspaceState extends State<EmergencyWorkspace> {
  final drafts = <Map<String, Object>>[];

  bool saving = false;
  bool confirmingDiscard = false;
  final attempted = Set<Map<String, Object>>.identity();
  final confirmed = <Map<String, Object>>[];

  Future<void> save() async {
    final callback = widget.saveEvent;
    if (callback == null || saving) return;
    setState(() => saving = true);
    try {
      while (drafts.isNotEmpty) {
        final event = drafts.first;
        attempted.add(event);
        await callback(event);
        if (!mounted) return;
        setState(() {
          attempted.remove(event);
          confirmed.add(event);
          drafts.removeAt(0);
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Guardado incompleto. Conserva los pendientes y reintenta.')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> discardUnsent() async {
    if (saving || confirmingDiscard || !drafts.any((event) => !attempted.contains(event))) return;
    confirmingDiscard = true;
    final accepted = await showDialog<bool>(context: context, builder: (context) =>
      AlertDialog(title: const Text('Descartar borradores sin enviar'),
        content: const Text('Se perderán los borradores que nunca se enviaron. Los registros con resultado de guardado incierto se conservarán para reintentar.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Descartar')),
        ]));
    confirmingDiscard = false;
    if (!mounted || accepted != true) return;
    setState(() => drafts.removeWhere((event) => !attempted.contains(event)));
  }

  Future<void> intake() async {
    final result = await Navigator.of(context).push<Map<String, String>>(
      MaterialPageRoute(builder: (_) => EmergencyIntakeScreen(
        patientName: widget.patientName,
        species: widget.species,
        reptile: widget.reptile,
      )),
    );
    if (!mounted || result == null) return;
    setState(() => drafts.add({'kind': 'intake', 'observed_at': DateTime.now().toUtc().toIso8601String(), 'fields': result}));
  }

  Future<void> assessment() async {
    final result = await Navigator.of(context).push<Map<String, Object>>(
      MaterialPageRoute(builder: (_) => EmergencyAssessmentScreen(
        species: widget.species,
      )),
    );
    if (!mounted || result == null) return;
    setState(() => drafts.add(result));
  }

  Future<void> resuscitation() async {
    final result = await Navigator.of(context).push<List<Map<String, String>>>(
      MaterialPageRoute(builder: (_) => const ResuscitationScreen()),
    );
    if (!mounted || result == null) return;
    setState(() => drafts.addAll(result.map((event) => <String, Object>{
      'kind': 'rcp',
      'fields': event,
    })));
  }

  bool loadingToxicology = false;

  Future<void> toxicology() async {
    if (loadingToxicology) return;
    setState(() => loadingToxicology = true);
    ToxicologyCatalog? catalog;
    try {
      catalog = await loadToxicologyCatalog();
    } catch (_) {
      // Clinical capture remains available if the reference asset fails.
    }
    if (!mounted) return;
    setState(() => loadingToxicology = false);
    final result = await Navigator.of(context).push<Map<String, Object>>(
      MaterialPageRoute(builder: (_) => ToxicologyScreen(species: widget.species, catalog: catalog)),
    );
    if (!mounted || result == null) return;
    setState(() => drafts.add(result));
  }

  Future<void> transfusion() async {
    final result = await Navigator.of(context).push<List<Map<String, String>>>(
      MaterialPageRoute(builder: (_) => TransfusionScreen(
        patientName: widget.patientName, species: widget.species,
      )),
    );
    if (!mounted || result == null) return;
    setState(() => drafts.addAll(result.map((event) => <String, Object>{
      'kind': 'transfusion', 'fields': event,
    })));
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: drafts.isEmpty && !saving,
    child: Scaffold(
    appBar: AppBar(title: const Text('Urgencias y cuidados críticos')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(widget.patientName),
        Text(widget.species),
        Text('Pendientes: ${drafts.length} · Confirmados en esta sesión: ${confirmed.length}'),
        if (widget.saveEvent != null)
          FilledButton(onPressed: saving || drafts.isEmpty ? null : save,
            child: Text(saving ? 'Guardando…' : 'Guardar pendientes')),
        if (drafts.isNotEmpty) const Text('Guarda los pendientes antes de salir.'),
        if (drafts.any((event) => !attempted.contains(event)))
          OutlinedButton(onPressed: saving ? null : discardUnsent, child: const Text('Descartar borradores sin enviar')),
        if (drafts.any(attempted.contains))
          const Text('Hay registros enviados sin confirmación. Reintenta antes de salir.'),
        for (final row in widget.history)
          ListTile(title: Text(row['kind'].toString()),
            subtitle: Text('${row['observed_at']} · ${row['payload']}')),
        FilledButton(onPressed: saving ? null : intake, child: const Text('Ingreso y triaje')),
        FilledButton(onPressed: saving ? null : assessment, child: const Text('Evaluación e intervención')),
        FilledButton(onPressed: saving ? null : resuscitation, child: const Text('Registro de RCP')),
        FilledButton(onPressed: saving ? null : transfusion, child: const Text('Registro de transfusión')),
        FilledButton(onPressed: saving || loadingToxicology ? null : toxicology, child: const Text('Toxicología e intoxicaciones')),
        const SizedBox(height: 16),
        const Text('Herramientas compartidas'),
        for (final tool in const {
          'dose': 'Dosis', 'cri': 'CRI', 'fluids': 'Fluidoterapia',
          'fisiologia': 'Constantes fisiológicas', 'laboratorio': 'Laboratorio',
        }.entries)
          OutlinedButton(
            onPressed: widget.openTool == null ? null :
                () => widget.openTool!(context, tool.key),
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
            subtitle: Text((draft['fields'] as Map).entries
                .where((e) => e.value.toString().isNotEmpty)
                .map((e) => '${e.key}: ${e.value}').join('\n')),
          ),
      ],
    ),
    ),
  );
}
