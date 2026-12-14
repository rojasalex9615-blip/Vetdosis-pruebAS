import 'package:flutter/material.dart';

import '../../core/presentation/unsaved_form_scope.dart';
import '../domain/patient_identification.dart';

class PatientIdentificationScreen extends StatefulWidget {
  const PatientIdentificationScreen({
    super.key,
    required this.repository,
    required this.clinic,
    required this.patient,
  });
  final PatientIdentificationRepository repository;
  final String clinic, patient;

  @override
  State<PatientIdentificationScreen> createState() =>
      _PatientIdentificationScreenState();
}

class _PatientIdentificationScreenState
    extends State<PatientIdentificationScreen> {
  final fields = {
    for (final key in patientIdentificationFields.keys)
      key: TextEditingController(),
  };
  final exit = FormExitController();
  Map<String, String> saved = const {};
  int? version;
  bool busy = false;
  String? message;

  Map<String, String> get values => {
    for (final entry in fields.entries)
      if (entry.value.text.trim().isNotEmpty)
        entry.key: entry.value.text.trim(),
  };

  bool get dirty {
    final current = values;
    return saved.length != current.length ||
        current.entries.any((entry) => saved[entry.key] != entry.value);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    exit.dispose();
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final result = await widget.repository.readIdentification(
        widget.clinic,
        widget.patient,
      );
      if (!mounted) return;
      setState(() {
        version = result.version;
        saved = {
          for (final entry in result.fields.entries)
            if (fields.containsKey(entry.key)) entry.key: entry.value,
        };
        for (final c in fields.entries) {
          c.value.text = saved[c.key] ?? '';
        }
      });
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              message = 'La identificación no está disponible para esta ficha.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> submit() async {
    final currentVersion = version;
    if (busy || currentVersion == null || !dirty) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await widget.repository.saveIdentification(
        widget.clinic,
        widget.patient,
        values,
        currentVersion,
      );
      if (mounted) exit.close(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        message = e.toString().contains('patient_identification_conflict')
            ? 'Alguien cambió esta ficha. Conserva tus cambios y revisa los datos actualizados antes de reemplazarlos.'
            : 'No se guardó la identificación. Tus cambios siguen en esta pantalla.';
      });
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => UnsavedFormScope(
    controller: exit,
    dirty: dirty,
    busy: busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Identificación opcional')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Puedes dejar todo en blanco. Estos datos se guardan en el expediente; VetDosis no da de alta al animal en un padrón oficial.',
          ),
          if (busy) const LinearProgressIndicator(),
          if (version != null)
            for (final entry in patientIdentificationFields.entries)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  controller: fields[entry.key],
                  enabled: !busy,
                  maxLength: entry.value.$2,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: entry.value.$1),
                ),
              ),
          if (message != null) Text(message!),
          if (version == null && !busy)
            TextButton(onPressed: load, child: const Text('Volver a intentar')),
          if (version != null)
            FilledButton(
              onPressed: !busy && dirty ? submit : null,
              child: const Text('Guardar identificación'),
            ),
        ],
      ),
    ),
  );
}
