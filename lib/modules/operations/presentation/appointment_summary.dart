import '../../../vet_ui/vet_format.dart';
import '../../../core/widgets/accent_glow.dart';
import 'package:flutter/material.dart';
import '../../../vet_ui/vet_components.dart';

String appointmentKindLabel(Object? kind) => switch (kind) {
  'consulta' => 'Consulta',
  'seguimiento' => 'Revisión / seguimiento',
  'estetica' => 'Estética / baño / peluquería',
  'cirugia' => 'Cirugía',
  'analisis' => 'Análisis / toma de muestras',
  'hospital_visita' => 'Visita de hospitalizado',
  'vacunacion' => 'Vacunación / desparasitación',
  'entrega' => 'Entrega / alta',
  'visita_campo' => 'Visita a campo o granja',
  'otro' => 'Otro servicio',
  _ => 'Cita',
};

/// Uses only the currently loaded, authorized appointment rows.
class AppointmentSummary extends StatelessWidget {
  const AppointmentSummary({
    super.key,
    required this.rows,
    required this.selectedState,
    required this.onStateChanged,
  });
  final List<Map<String, dynamic>> rows;
  final String? selectedState;
  final ValueChanged<String?> onStateChanged;
  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final todayCount = rows
        .where(
          (row) => DateUtils.isSameDay(
            DateTime.parse(row['starts_at'] as String).toLocal(),
            today,
          ),
        )
        .length;
    const states = {
      'agendado': 'Agendadas',
      'en_atencion': 'En atención',
      'listo': 'Listas',
      'entregado': 'Entregadas',
      'cancelado': 'Canceladas',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VetCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${VetFormat.plural(todayCount, 'cita', 'citas')} para hoy · ${VetFormat.plural(rows.length, 'cita cargada', 'citas cargadas')}',
              ),
              const SizedBox(height: 6),
              Text(
                'Horarios del dispositivo · Desliza para ver todos los estados.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              glowChip(
                ChoiceChip(
                  label: Text('Todas (${rows.length})'),
                  selected: selectedState == null,
                  onSelected: (_) => onStateChanged(null),
                ),
              ),
              for (final state in states.entries)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: glowChip(
                    ChoiceChip(
                      label: Text(
                        '${state.value} (${rows.where((a) => a['state'] == state.key).length})',
                      ),
                      selected: selectedState == state.key,
                      onSelected: (_) => onStateChanged(state.key),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

class AppointmentDetails extends StatelessWidget {
  const AppointmentDetails({
    super.key,
    required this.appointment,
    required this.stateLabel,
  });
  final Map<String, dynamic> appointment;
  final String stateLabel;
  @override
  Widget build(BuildContext context) {
    final date = DateTime.parse(appointment['starts_at'] as String).toLocal();
    final theme = Theme.of(context);
    // Algunos registros viejos traen la cadena «null» en notas. Se pintaba
    // como una linea suelta debajo del estado de la cita.
    final notes = (appointment['notes']?.toString() ?? '').trim();
    final hasNotes = notes.isNotEmpty && notes.toLowerCase() != 'null';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                '${VetFormat.dateTimeFromIso(date.toIso8601String())}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  stateLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          if (hasNotes)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(notes)),
        ],
      ),
    );
  }
}
