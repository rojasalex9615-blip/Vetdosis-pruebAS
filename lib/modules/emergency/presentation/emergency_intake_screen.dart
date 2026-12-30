import '../../../vet_ui/vet_theme.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/clinical_panel.dart';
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
        ClinicalPanel(
          widget.patientName,
          VetIcons.heartPulse,
          accent: VetColors.brandSky,
          children: [Text(widget.species)],
        ),
        const VetNotice(
          kind: VetBadgeKind.warning,
          icon: VetIcons.warningTriangle,
          text: 'Borrador local · sin guardar en expediente',
        ),
        const SizedBox(height: 16),
        TextField(
          controller: reason,
          decoration: const InputDecoration(
            alignLabelWithHint: true,
            labelText: 'Motivo de consulta',
          ),
          maxLines: 3,
        ),
        const SizedBox(height: 16),
        ClinicalPanel(
          'Prioridad manual (SET-MAT, Valderrama Falla 2023)',
          VetIcons.clipboardCheck,
          accent: VetColors.lilac,
          children: [
            const Text(
              'Referencia documental; aplicabilidad por especie pendiente.',
            ),
            if (!widget.reptile)
              Wrap(
                spacing: 8,
                children: [
                  for (final code in ['I', 'II', 'III', 'IV', 'V'])
                    ChoiceChip(
                      label: Text(code),
                      selected: priority == code,
                      onSelected: (selected) =>
                          setState(() => priority = selected ? code : null),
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
          ],
        ),
        TextField(
          controller: findings,
          decoration: const InputDecoration(
            alignLabelWithHint: true,
            labelText: 'Hallazgos iniciales',
          ),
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
