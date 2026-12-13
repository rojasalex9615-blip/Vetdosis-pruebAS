import 'package:flutter/material.dart';

import '../../patients/domain/patient_models.dart';
import '../../patients/domain/registry_dose_weight.dart';

/// Shows only patient identity and the selected patient's most recent weight.
class RegistryDoseWeightPicker extends StatefulWidget {
  const RegistryDoseWeightPicker({
    super.key,
    required this.loadPatients,
    required this.loadWeight,
    required this.current,
    required this.session,
  });

  final Future<List<VetPatient>> Function() loadPatients;
  final Future<RegistryDoseWeight?> Function(VetPatient) loadWeight;
  final bool Function() current;
  final Listenable session;

  @override
  State<RegistryDoseWeightPicker> createState() =>
      _RegistryDoseWeightPickerState();
}

class _RegistryDoseWeightPickerState extends State<RegistryDoseWeightPicker> {
  List<VetPatient> patients = [];
  VetPatient? selected;
  RegistryDoseWeight? weight;
  bool busy = true;
  String query = '';
  String? notice;
  int revision = 0;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_sessionChanged);
    _load();
  }

  void _sessionChanged() {
    if (!mounted || widget.current()) return;
    setState(() {
      revision++;
      patients = [];
      selected = null;
      weight = null;
      busy = false;
      notice = 'La sesión cambió. Vuelve a abrir la selección.';
    });
  }

  Future<void> _load() async {
    final request = ++revision;
    try {
      final rows = await widget.loadPatients();
      if (!mounted || revision != request || !widget.current()) return;
      setState(() => patients = rows);
    } catch (_) {
      if (mounted && revision == request) {
        setState(() => notice = 'No se pudo consultar el padrón autorizado.');
      }
    } finally {
      if (mounted && revision == request) setState(() => busy = false);
    }
  }

  Future<void> _select(VetPatient patient) async {
    if (!widget.current()) return;
    final request = ++revision;
    setState(() {
      selected = patient;
      weight = null;
      notice = null;
      busy = true;
    });
    try {
      final value = await widget.loadWeight(patient);
      if (!mounted || revision != request || !widget.current()) return;
      setState(() {
        weight = value;
        if (value == null) {
          notice =
              'No hay un peso válido en este expediente. Puedes '
              'volver atrás y capturarlo manualmente para el cálculo.';
        }
      });
    } catch (_) {
      if (mounted && revision == request) {
        setState(() => notice = 'No se pudo comprobar el peso del expediente.');
      }
    } finally {
      if (mounted && revision == request) setState(() => busy = false);
    }
  }

  void _reset() => setState(() {
    revision++;
    selected = null;
    weight = null;
    query = '';
    notice = null;
    busy = false;
  });

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Peso del expediente')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (busy) const LinearProgressIndicator(),
        if (notice != null) Text(notice!),
        if (selected case final patient?) ...[
          Text(patient.name, style: Theme.of(context).textTheme.titleLarge),
          Text(patient.species),
          if (weight case final value?) ...[
            Text('Peso registrado: ${value.kg} kg · ${value.date}'),
            const Text('Origen: historial de peso del expediente.'),
            FilledButton(
              onPressed: busy || !widget.current()
                  ? null
                  : () => Navigator.pop(context, value),
              child: const Text('Confirmar este peso'),
            ),
          ],
          TextButton(
            onPressed: _reset,
            child: const Text('Elegir otro paciente'),
          ),
        ] else if (widget.current()) ...[
          TextField(
            decoration: const InputDecoration(labelText: 'Buscar en el padrón'),
            onChanged: (value) => setState(() => query = value.trim()),
          ),
          if (!busy && patients.isEmpty && notice == null)
            const Text('No hay pacientes disponibles en esta clínica.'),
          for (final patient
              in patients
                  .where(
                    (p) => p.name.toLowerCase().contains(query.toLowerCase()),
                  )
                  .take(30))
            ListTile(
              title: Text(patient.name),
              subtitle: Text(patient.species),
              onTap: () => _select(patient),
            ),
        ],
      ],
    ),
  );
}
