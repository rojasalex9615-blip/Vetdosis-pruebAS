import '../../../vet_ui/record_typography.dart';
import '../../../vet_ui/vet_theme.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/clinical_panel.dart';
import 'package:flutter/material.dart';
import '../domain/operations_repository.dart';

class AppointmentPatientPicker extends StatefulWidget {
  const AppointmentPatientPicker({
    super.key,
    required this.repository,
    required this.clinic,
    this.initialQuery = '',
  });
  final AppointmentPatientRepository repository;
  final String clinic, initialQuery;
  @override
  State<AppointmentPatientPicker> createState() =>
      _AppointmentPatientPickerState();
}

class _AppointmentPatientPickerState extends State<AppointmentPatientPicker> {
  late final query = TextEditingController(text: widget.initialQuery);
  @override
  void initState() {
    super.initState();
    if (widget.initialQuery.isNotEmpty) search();
  }

  List<Map<String, dynamic>> results = [];
  bool busy = false, searched = false;
  String? error;
  int revision = 0;
  @override
  void dispose() {
    revision++;
    query.dispose();
    super.dispose();
  }

  Future<void> search() async {
    final text = query.text.trim();
    final request = ++revision;
    setState(() {
      results = [];
      error = null;
      searched = false;
      busy = text.isNotEmpty;
    });
    if (text.isEmpty) return;
    try {
      final rows = await widget.repository.searchPatients(widget.clinic, text);
      if (!mounted || request != revision) return;
      setState(() {
        results = rows;
        searched = true;
      });
    } catch (_) {
      if (mounted && request == revision) {
        setState(
          () => error = 'No se pudo buscar. Revisa la conexión y tus permisos.',
        );
      }
    } finally {
      if (mounted && request == revision) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Paciente de la cita')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const VetNotice(
          text: 'Solo se muestran coincidencias permitidas por tus permisos.',
        ),
        const SizedBox(height: 12),
        TextField(
          controller: query,
          maxLength: 120,
          decoration: const InputDecoration(
            labelText: 'Buscar en expedientes',
            hintText: 'Nombre, especie, tutor, teléfono o nota clínica',
            hintMaxLines: 3,
          ),
          onChanged: (_) => setState(() {
            revision++;
            results = [];
            searched = false;
            busy = false;
            error = null;
          }),
          onSubmitted: (_) => search(),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: busy ? null : search,
          child: const Text('Buscar paciente'),
        ),
        if (busy) const LinearProgressIndicator(),
        if (error != null) VetNotice(text: error!, kind: VetBadgeKind.danger),
        if (searched && results.isEmpty)
          const VetNotice(
            icon: VetIcons.searchOff,
            text: 'No se encontraron pacientes con ese nombre.',
          ),
        if (results.length == 50)
          const Text(
            'Se muestran hasta 50 coincidencias. Escribe un nombre más específico.',
          ),
        for (final patient in results)
          ClinicalRecordCard(
            child: ListTile(
              leading: const VetIconBox(
                icon: VetIcons.paw,
                accent: VetColors.turquoise,
                size: 34,
                softGlyphGlow: true,
              ),
              title: Text(patient['name'], style: context.recordTitle),
              subtitle: Text(
                [
                  patient['species'],
                  if ((patient['owner_name'] as String? ?? '').isNotEmpty)
                    'Tutor: ${patient['owner_name']}',
                  if ((patient['owner_phone'] as String? ?? '').isNotEmpty)
                    patient['owner_phone'],
                ].join('\n'),
                style: context.recordNote,
              ),
              onTap: () => Navigator.pop(context, patient),
            ),
          ),
        const SizedBox(height: 8),
        const Divider(),
        TextButton(
          onPressed: busy
              ? null
              : () => Navigator.pop(context, <String, dynamic>{}),
          child: const Text('Agendar sin expediente vinculado'),
        ),
        Text(
          'Agendar sin expediente no crea un paciente ni un propietario. Puedes registrar sus datos desde Pacientes.',
          style: context.recordNote,
        ),
      ],
    ),
  );
}
