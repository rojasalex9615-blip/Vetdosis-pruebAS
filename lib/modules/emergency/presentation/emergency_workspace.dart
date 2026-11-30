import 'package:flutter/material.dart';
import 'emergency_intake_screen.dart';
import 'emergency_assessment_screen.dart';
import 'resuscitation_screen.dart';
import 'transfusion_screen.dart';

class EmergencyWorkspace extends StatefulWidget {
  const EmergencyWorkspace({
    super.key,
    required this.patientName,
    required this.species,
    this.reptile = false,
    this.openTool,
  });

  final String patientName, species;
  final bool reptile;
  final void Function(BuildContext context, String tool)? openTool;

  @override
  State<EmergencyWorkspace> createState() => _EmergencyWorkspaceState();
}

class _EmergencyWorkspaceState extends State<EmergencyWorkspace> {
  final drafts = <Map<String, Object>>[];

  Future<void> intake() async {
    final result = await Navigator.of(context).push<Map<String, String>>(
      MaterialPageRoute(builder: (_) => EmergencyIntakeScreen(
        patientName: widget.patientName,
        species: widget.species,
        reptile: widget.reptile,
      )),
    );
    if (!mounted || result == null) return;
    setState(() => drafts.add({'kind': 'intake', 'fields': result}));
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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Urgencias y cuidados críticos')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(widget.patientName),
        Text(widget.species),
        const Text('Borrador temporal: no guardado en expediente.'),
        FilledButton(onPressed: intake, child: const Text('Ingreso y triaje')),
        FilledButton(onPressed: assessment, child: const Text('Evaluación e intervención')),
        FilledButton(onPressed: resuscitation, child: const Text('Registro de RCP')),
        FilledButton(onPressed: transfusion, child: const Text('Registro de transfusión')),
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
        for (final draft in drafts)
          ListTile(
            title: Text(switch (draft['kind']) {
              'intake' => 'Ingreso',
              'intervention' => 'Intervención',
              'rcp' => 'RCP',
              'transfusion' => 'Transfusión',
              _ => 'Evaluación',
            }),
            subtitle: Text((draft['fields'] as Map).entries
                .where((e) => e.value.toString().isNotEmpty)
                .map((e) => '${e.key}: ${e.value}').join('\n')),
          ),
      ],
    ),
  );
}
