import '../../../vet_ui/vet_format.dart';
import '../../../core/widgets/accent_glow.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/contrast.dart';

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
    required this.expanded,
    required this.additionalFilters,
    required this.onToggle,
    required this.selectedState,
    required this.onStateChanged,
  });
  final List<Map<String, dynamic>> rows;
  final bool expanded, additionalFilters;
  final VoidCallback onToggle;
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
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${VetFormat.plural(todayCount, 'cita', 'citas')} para hoy · ${VetFormat.plural(rows.length, 'cita cargada', 'citas cargadas')}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            TextButton.icon(
              onPressed: onToggle,
              icon: const Icon(Icons.tune_rounded, size: 18),
              label: Text(
                selectedState != null
                    ? states[selectedState] ?? 'Estado'
                    : additionalFilters
                    ? 'Filtros activos'
                    : 'Filtros',
              ),
            ),
          ],
        ),
        if (expanded) ...[
          Text(
            'Horarios del dispositivo',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              glowChip(
                ChoiceChip(
                  label: Text('Todas (${rows.length})'),
                  selected: selectedState == null,
                  onSelected: (_) => onStateChanged(null),
                ),
              ),
              for (final state in states.entries)
                glowChip(
                  ChoiceChip(
                    label: Text(
                      '${state.value} (${rows.where((a) => a['state'] == state.key).length})',
                    ),
                    selected: selectedState == state.key,
                    onSelected: (_) => onStateChanged(state.key),
                  ),
                ),
            ],
          ),
        ],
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
    final accent = _stateColor(appointment['state']);
    final theme = Theme.of(context);
    final background = composite(accent, .15, theme.colorScheme.surface);
    final ink = readableOn(accent, background, objetivo: 4.5);
    final icon = switch (appointment['state']) {
      'agendado' => Icons.schedule_rounded,
      'en_atencion' => Icons.monitor_heart_outlined,
      'listo' => Icons.check_circle_outline,
      'entregado' => Icons.done_all,
      'cancelado' => Icons.cancel_outlined,
      _ => Icons.info_outline,
    };
    // Algunos registros viejos traen la cadena «null» en notas. Se pintaba
    // como una linea suelta debajo del estado de la cita.
    final notes = (appointment['notes']?.toString() ?? '').trim();
    final hasNotes = notes.isNotEmpty && notes.toLowerCase() != 'null';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: background,
              border: Border.all(color: ink.withValues(alpha: .25)),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: ink),
                const SizedBox(width: 5),
                Flexible(child: Text(
                  stateLabel,
                  style: theme.textTheme.labelMedium?.copyWith(color: ink),
                )),
              ],
            ),
          ),
          if (hasNotes)
            Padding(padding: const EdgeInsets.only(top: 8), child: Text(notes)),
        ],
      ),
    );
  }
}

Color _stateColor(Object? state) => switch (state) {
  'agendado' => const Color(0xff5266c9),
  'en_atencion' => const Color(0xff007d79),
  'listo' => const Color(0xff8743bf),
  'entregado' => const Color(0xff48744b),
  'cancelado' => const Color(0xffa34353),
  _ => const Color(0xff596677),
};

class AppointmentTimelineEntry extends StatelessWidget {
  const AppointmentTimelineEntry({
    super.key,
    required this.appointment,
    required this.child,
  });
  final Map<String, dynamic> appointment;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final date = DateTime.parse(appointment['starts_at'] as String).toLocal();
    final theme = Theme.of(context);
    final accent = readableOn(
      _stateColor(appointment['state']),
      theme.scaffoldBackgroundColor,
    );
    final time =
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
    return Stack(
      children: [
        Positioned(
          top: 0,
          bottom: 0,
          left: 6,
          child: Container(width: 2, color: theme.colorScheme.outlineVariant),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AccentGlow(
                  color: accent,
                  radius: 8,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: accent,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          time,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        VetFormat.date(date),
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 0, 16),
              child: child,
            ),
          ],
        ),
      ],
    );
  }
}
