import 'package:flutter/material.dart';

/// Draft UI; does not persist or assign clinical priority automatically.
class EmergencyIntakeScreen extends StatefulWidget {
  const EmergencyIntakeScreen({
    super.key,
    required this.patientName,
    required this.species,
    this.reptile = false,
  });

  final String patientName, species;
  final bool reptile;

  @override
  State<EmergencyIntakeScreen> createState() => _EmergencyIntakeScreenState();
}

class _EmergencyIntakeScreenState extends State<EmergencyIntakeScreen> {
  final reason = TextEditingController();
  final environment = TextEditingController();
  final findings = TextEditingController();
  String? priority;

  @override
  void dispose() {
    reason.dispose();
    environment.dispose();
    findings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ingreso y triaje')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(widget.patientName),
        Text(widget.species),
        const Text('Borrador local · sin guardar en expediente'),
        TextField(
          controller: reason,
          decoration: const InputDecoration(labelText: 'Motivo de consulta'),
          maxLines: 3,
        ),
        const SizedBox(height: 16),
        const Text('Prioridad manual (SET-MAT, Valderrama Falla 2023)'),
        const Text('Referencia documental; aplicabilidad por especie pendiente.'),
        if (!widget.reptile)
          Wrap(
            spacing: 8,
            children: [
              for (final code in ['I', 'II', 'III', 'IV', 'V'])
                ChoiceChip(
                  label: Text(code),
                  selected: priority == code,
                  onSelected: (selected) => setState(
                    () => priority = selected ? code : null,
                  ),
                ),
            ],
          ),
        if (widget.reptile) ...[
          const Text('Prioridad: registrar criterio clínico en hallazgos.'),
          TextField(
            controller: environment,
            decoration: const InputDecoration(
              labelText: 'Hábitat, temperatura, humedad y UVB',
            ),
            maxLines: 4,
          ),
        ],
        TextField(
          controller: findings,
          decoration: const InputDecoration(labelText: 'Hallazgos iniciales'),
          maxLines: 4,
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(<String, String>{
            'reason': reason.text.trim(),
            'findings': findings.text.trim(),
            if (widget.reptile) 'environment': environment.text.trim(),
            if (priority != null && !widget.reptile) ...{
              'scale_id': 'set_mat_valderrama_2023',
              'scale_code': priority!,
            },
          }),
          child: const Text('Continuar con borrador'),
        ),
      ],
    ),
  );
}
