import 'dart:async';
import 'package:flutter/material.dart';
import '../domain/booking_calendar.dart';
import 'appointment_calendar.dart';
import 'booking_hours_screen.dart';
import 'operations_view_model.dart';

class AppointmentBookingPanel extends StatefulWidget {
  const AppointmentBookingPanel({
    super.key,
    required this.repository,
    required this.clinic,
    required this.people,
    required this.appointments,
    required this.selectedDay,
    required this.onDateChanged,
  });
  final AppointmentBookingRepository repository;
  final String clinic;
  final Map<String, String> people;
  final List<Map<String, dynamic>> appointments;
  final DateTime? selectedDay;
  final ValueChanged<DateTime> onDateChanged;
  @override
  State<AppointmentBookingPanel> createState() =>
      _AppointmentBookingPanelState();
}

class _AppointmentBookingPanelState extends State<AppointmentBookingPanel>
    with WidgetsBindingObserver {
  late DateTime month = DateTime(
    (widget.selectedDay ?? DateTime.now()).year,
    (widget.selectedDay ?? DateTime.now()).month,
  );
  String? professional, error;
  Map<String, dynamic>? workspace;
  Map<DateTime, BookingDay> days = {};
  bool busy = false, foreground = true;
  int generation = 0;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (foreground && !busy) load();
    });
  }

  @override
  void didUpdateWidget(covariant AppointmentBookingPanel old) {
    super.didUpdateWidget(old);
    if (widget.clinic != old.clinic || widget.repository != old.repository) {
      professional = null;
      workspace = null;
      days = {};
      load();
    }
    final selected = widget.selectedDay;
    if (selected != null &&
        !DateUtils.isSameDay(selected, old.selectedDay) &&
        (selected.month != month.month || selected.year != month.year)) {
      month = DateTime(selected.year, selected.month);
      load();
    }
    if (professional != null && !widget.people.containsKey(professional)) {
      professional = null;
      days = {};
      load();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground) {
      load();
    } else {
      generation++;
      if (mounted) {
        setState(() {
          workspace = null;
          days = {};
          busy = false;
        });
      }
    }
  }

  @override
  void dispose() {
    generation++;
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> load() async {
    final attempt = ++generation;
    setState(() {
      busy = true;
      error = null;
      days = {};
    });
    try {
      final result = await widget.repository.bookingCalendar(
        widget.clinic,
        month,
        professional,
      );
      if (!mounted || attempt != generation || !foreground) return;
      final parsed = <DateTime, BookingDay>{};
      for (final raw in result['days'] as List) {
        final row = Map<String, dynamic>.from(raw as Map);
        final date = DateTime.parse(row['day'] as String);
        if (date.year != month.year || date.month != month.month) {
          throw const FormatException('Calendario de otro mes.');
        }
        parsed[DateUtils.dateOnly(date)] = BookingDay.read(row);
      }
      setState(() {
        workspace = result;
        days = parsed;
      });
    } catch (e) {
      if (mounted && attempt == generation) {
        setState(() {
          workspace = null;
          days = {};
          error = operationError(e);
        });
      }
    } finally {
      if (mounted && attempt == generation) setState(() => busy = false);
    }
  }

  Future<void> configure() async {
    final data = workspace;
    if (data == null || data['can_configure'] != true) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => BookingHoursScreen(
          repository: widget.repository,
          clinic: widget.clinic,
          initial: Map<String, dynamic>.from(data['config'] as Map),
        ),
      ),
    );
    if (saved == true && mounted) await load();
  }

  @override
  Widget build(BuildContext context) {
    final config = Map<String, dynamic>.from(
      workspace?['config'] as Map? ?? {},
    );
    final selected = widget.selectedDay;
    final day = selected == null ? null : days[DateUtils.dateOnly(selected)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: DropdownButtonFormField<String>(
            initialValue: professional,
            key: ValueKey(professional),
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Responsable'),
            items: [
              for (final p in widget.people.entries)
                DropdownMenuItem(
                  value: p.key,
                  child: Text(p.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) {
              setState(() => professional = value);
              load();
            },
          ),
        ),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (workspace?['can_configure'] == true)
          TextButton.icon(
            onPressed: busy ? null : configure,
            icon: const Icon(Icons.schedule),
            label: const Text('Configurar apertura y horario de servicios'),
          ),
        if (!busy && error == null && (config['revision'] ?? 0) == 0)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'La clínica aún no configuró sus horarios. Se muestran citas, sin suponer espacios disponibles.',
            ),
          ),
        if (!busy && (config['revision'] ?? 0) != 0 && professional == null)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Elige un responsable para consultar sus espacios dentro del horario de servicios.',
            ),
          ),
        AppointmentCalendar(
          appointments: widget.appointments,
          selectedDay: widget.selectedDay,
          today: DateTime.tryParse('${workspace?['today'] ?? ''}'),
          availability: days,
          unavailable: busy || error != null,
          clinicTimezone: config['timezone'] as String?,
          firstDate: DateTime(DateTime.now().year, DateTime.now().month - 5, 1),
          lastDate: DateTime(DateTime.now().year + 5, 12, 31),
          onMonthChanged: (value) {
            month = value;
            load();
          },
          onDateChanged: widget.onDateChanged,
        ),
        if (day != null && !busy)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(day.label, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                if (day.freeWindows.isNotEmpty) ...[
                  const Text(
                    'Intervalos libres según el fin previsto de cada cita',
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final window in day.freeWindows)
                        Chip(label: Text('${window['label']}')),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                const Text('Bloques de una hora'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final slot in day.slots)
                      Chip(
                        avatar: Icon(
                          slot['free'] == true
                              ? Icons.check_circle_outline
                              : Icons.event_busy,
                          size: 18,
                        ),
                        label: Text(
                          '${slot['label']} · ${slot['free'] == true ? 'Libre' : 'Ocupado'}',
                        ),
                      ),
                  ],
                ),
                const Text(
                  'Espacios de una hora. Para un servicio con duración distinta, se comprueba el intervalo completo al guardar la cita.',
                ),
              ],
            ),
          ),
      ],
    );
  }
}
