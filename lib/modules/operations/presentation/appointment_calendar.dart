import '../../../core/widgets/glass_surface.dart';
import '../../../core/widgets/workspace_panel.dart';
import '../domain/booking_calendar.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/widgets/accent_glow.dart';
import '../../../vet_ui/vet_format.dart';
import '../../../vet_ui/vet_icons.dart';

/// The same contrast pair is used for the monthly and weekly selectors.
BoxDecoration selectedDayFinish(ColorScheme colors, double radius) {
  final dark = colors.brightness == Brightness.dark;
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        colors.primary,
        dark ? const Color(0xffb9adff) : const Color(0xff5747b6),
      ],
    ),
  );
}

/// Marks loaded appointments, never infers free capacity from missing records.
class AppointmentCalendar extends StatefulWidget {
  const AppointmentCalendar({
    super.key,
    required this.appointments,
    required this.selectedDay,
    required this.onDateChanged,
    required this.firstDate,
    required this.lastDate,
    this.today,
    this.availability = const {},
    this.onMonthChanged,
    this.clinicTimezone,
    this.unavailable = false,
  });
  final List<Map<String, dynamic>> appointments;
  final DateTime? selectedDay, today;
  final DateTime firstDate, lastDate;
  final ValueChanged<DateTime> onDateChanged;
  final bool unavailable;
  final Map<DateTime, BookingDay> availability;
  final ValueChanged<DateTime>? onMonthChanged;
  final String? clinicTimezone;
  @override
  State<AppointmentCalendar> createState() => _AppointmentCalendarState();
}

class _AppointmentCalendarState extends State<AppointmentCalendar> {
  late DateTime month = DateUtils.dateOnly(
    widget.selectedDay ?? now,
  ).copyWith(day: 1);
  DateTime get now => DateUtils.dateOnly(widget.today ?? DateTime.now());
  static const months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  @override
  void didUpdateWidget(covariant AppointmentCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!DateUtils.isSameDay(oldWidget.selectedDay, widget.selectedDay) &&
        widget.selectedDay != null) {
      month = DateTime(widget.selectedDay!.year, widget.selectedDay!.month);
    }
  }

  void selectDay(DateTime day) {
    if (day.year != month.year || day.month != month.month) {
      setState(() => month = DateTime(day.year, day.month));
      widget.onMonthChanged?.call(month);
    }
    widget.onDateChanged(day);
  }

  void changeMonth(int delta) {
    setState(() => month = DateTime(month.year, month.month + delta));
    widget.onMonthChanged?.call(month);
  }

  bool inRange(DateTime day) =>
      !day.isBefore(DateUtils.dateOnly(widget.firstDate)) &&
      !day.isAfter(DateUtils.dateOnly(widget.lastDate));
  bool canMove(int offset) {
    final candidate = DateTime(month.year, month.month + offset);
    return offset < 0
        ? !DateTime(
            candidate.year,
            candidate.month + 1,
            0,
          ).isBefore(DateUtils.dateOnly(widget.firstDate))
        : !candidate.isAfter(DateUtils.dateOnly(widget.lastDate));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final neu = theme.extension<WorkspaceStyle>()?.neumorphic == true &&
        !MediaQuery.highContrastOf(context);
    final counts = <DateTime, int>{};
    if (!widget.unavailable) {
      for (final row in widget.appointments) {
        if (row['state'] == 'cancelado') continue;
        final date = DateTime.tryParse('${row['starts_at'] ?? ''}')?.toLocal();
        if (date == null) continue;
        final day = DateUtils.dateOnly(date);
        counts.update(day, (n) => n + 1, ifAbsent: () => 1);
      }
    }
    final offset = month.weekday - 1;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final rows = ((offset + days) / 7).ceil();
    final selected = widget.selectedDay;
    final selectedBooking = selected == null
        ? null
        : widget.availability[DateUtils.dateOnly(selected)];
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final calendar = Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Mes anterior',
                onPressed: canMove(-1) ? () => changeMonth(-1) : null,
                icon: const Icon(VetIcons.chevronLeft),
              ),
              Expanded(
                child: TextButton(
                  onPressed: () async {
                    final day = await showDatePicker(
                      context: context,
                      initialDate: inRange(selected ?? now)
                          ? selected ?? now
                          : widget.firstDate,
                      firstDate: widget.firstDate,
                      lastDate: widget.lastDate,
                    );
                    if (day != null && mounted) selectDay(day);
                  },
                  child: Text(
                    '${months[month.month - 1]} ${month.year}',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Mes siguiente',
                onPressed: canMove(1) ? () => changeMonth(1) : null,
                icon: const Icon(VetIcons.chevronRight),
              ),
            ],
          ),
          Row(
            children: [
              for (final label in ['L', 'M', 'X', 'J', 'V', 'S', 'D'])
                Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var week = 0; week < rows; week++)
            Row(
              children: [
                for (var weekday = 0; weekday < 7; weekday++)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final number = week * 7 + weekday - offset + 1;
                        if (number < 1 || number > days) {
                          final adjacent = DateTime(
                            month.year,
                            month.month,
                            number,
                          );
                          return ExcludeSemantics(
                            child: SizedBox(
                              height: math.max(44, 32 * scale),
                              child: Center(
                                child: Text(
                                  '${adjacent.day}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant.withValues(
                                      alpha: .45,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }
                        final day = DateTime(month.year, month.month, number);
                        final booking = widget.unavailable
                            ? null
                            : widget.availability[day];
                        final count = booking?.booked ?? counts[day] ?? 0;
                        final isToday = DateUtils.isSameDay(day, now);
                        final isSelected = DateUtils.isSameDay(day, selected);
                        final enabled = inRange(day);
                        final selectionGlow = neu ? cs.primary : MediaQuery.highContrastOf(context)
                            ? cs.primary
                            : theme.brightness == Brightness.dark
                                ? const Color(0xff58e4dd)
                                : const Color(0xff00c7ce);
                        final accent = booking == null
                            ? (isToday ? cs.tertiary : cs.primary)
                            : booking.total == 0 && !booking.hasAvailability
                            ? cs.onSurfaceVariant
                            : !booking.hasAvailability
                            ? cs.error
                            : booking.limited
                            ? (theme.brightness == Brightness.dark
                                  ? const Color(0xFFFFC76A)
                                  : const Color(0xFF946000))
                            : cs.primary;
                        return Semantics(
                          selected: isSelected,
                          excludeSemantics: true,
                          onTap: enabled ? () => selectDay(day) : null,
                          button: true,
                          label:
                              '${VetFormat.date(day)}${isToday ? ', hoy' : ''}, ${widget.unavailable ? 'consulta no disponible' : VetFormat.plural(count, 'cita activa consultada', 'citas activas consultadas')}${booking == null ? '' : ', ${booking.label}'}',
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: AccentGlow(
                              color: isSelected ? selectionGlow : accent,
                              radius: 22,
                              emphasis: isSelected
                                  ? 1
                                  : isToday
                                  ? .55
                                  : .25,
                              enabled:
                                  enabled &&
                                  (isSelected ||
                                      isToday ||
                                      count > 0 ||
                                      (booking?.total ?? 0) > 0 ||
                                      booking?.hasAvailability == true),
                              child: Material(
                                color: isSelected
                                    ? selectionGlow.withValues(alpha: theme.brightness == Brightness.dark ? .25 : .28)
                                    : count > 0 ||
                                          booking != null &&
                                              (booking.total > 0 ||
                                                  booking.hasAvailability)
                                    ? accent.withValues(alpha: .10)
                                    : Colors.transparent,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(22),
                                  side: neu && isSelected && isToday
                                      ? BorderSide(color: cs.onPrimary, width: 2)
                                      : isSelected
                                      ? BorderSide(color: selectionGlow, width: 1.5)
                                      : isToday
                                      ? BorderSide(color: cs.tertiary)
                                      : BorderSide.none,
                                ),
                                child: InkWell(
                                  key: ValueKey(
                                    'calendar-day-${day.year}-${day.month}-${day.day}',
                                  ),
                                  borderRadius: BorderRadius.circular(22),
                                  onTap: enabled ? () => selectDay(day) : null,
                                  child: Ink(
                                    decoration: neu && isSelected
                                        ? selectedDayFinish(cs, 22)
                                        : null,
                                    height: math.max(40, 32 * scale),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Text(
                                            '$number',
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontWeight:
                                                      isSelected ||
                                                          isToday ||
                                                          count > 0
                                                      ? FontWeight.w700
                                                      : FontWeight.normal,
                                                  color: neu && isSelected
                                                      ? cs.onPrimary
                                                      : enabled
                                                      ? cs.onSurface
                                                      : cs.onSurfaceVariant
                                                            .withValues(
                                                              alpha: .45,
                                                            ),
                                                ),
                                          ),
                                        ),
                                        SizedBox(
                                          height: 5,
                                          child: count > 0
                                              ? Center(
                                                  child: Container(
                                                    width: 4,
                                                    height: 4,
                                                    decoration: BoxDecoration(
                                                      color: neu && isSelected && booking == null ? cs.onPrimary : accent,
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                                )
                                              : null,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            children: [
              Text(
                '● Con citas',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.primary),
              ),
              Text(
                '○ Hoy',
                style: theme.textTheme.bodySmall?.copyWith(color: cs.tertiary),
              ),
              TextButton(
                onPressed: inRange(now) ? () => selectDay(now) : null,
                child: const Text('Ir a hoy'),
              ),
            ],
          ),
          if (widget.availability.isNotEmpty && !widget.unavailable)
            const Text(
              'Turquesa: disponible · Ámbar: disponibilidad limitada · Rojo: sin espacios',
              style: TextStyle(fontSize: 12),
            ),
          if (selected != null)
            Text(
              '${VetFormat.date(selected)} · ${widget.unavailable ? 'Consulta no disponible' : VetFormat.plural(selectedBooking?.booked ?? counts[DateUtils.dateOnly(selected)] ?? 0, 'cita activa consultada', 'citas activas consultadas')}${selectedBooking == null ? '' : ', ${selectedBooking.label}'}',
              style: theme.textTheme.bodySmall,
            ),
          const SizedBox(height: 6),
          Text(
            widget.unavailable
                ? 'Espera a que termine la consulta o actualiza la agenda.'
                : widget.clinicTimezone == null
                ? 'Marcas de las citas consultadas; no indican cupos libres. Horarios del dispositivo.'
                : 'Disponibilidad por responsable · ${widget.clinicTimezone}. Las citas sin fin previsto reservan una hora.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
    if (!neu) return calendar;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GlassSurface(
        floating: true,
        padding: EdgeInsets.zero,
        radius: 24,
        child: calendar,
      ),
    );
  }
}
