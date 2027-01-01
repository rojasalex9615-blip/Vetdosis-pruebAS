import '../../../core/widgets/decision_dialog.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_theme.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/clinical_panel.dart';
import '../../../vet_ui/record_typography.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../domain/booking_calendar.dart';
import 'operations_view_model.dart';
import '../../patients/presentation/patient_view_model.dart'
    show newOperationId;

class BookingHoursScreen extends StatefulWidget {
  const BookingHoursScreen({
    super.key,
    required this.repository,
    required this.clinic,
    required this.initial,
  });
  final AppointmentBookingRepository repository;
  final String clinic;
  final Map<String, dynamic> initial;
  @override
  State<BookingHoursScreen> createState() => _BookingHoursScreenState();
}

class _BookingHoursScreenState extends State<BookingHoursScreen> {
  late final timezone = TextEditingController(
    text: widget.initial['timezone'] as String? ?? 'America/Mexico_City',
  );
  late final week = Map<String, dynamic>.from(
    jsonDecode(jsonEncode(widget.initial['week'] ?? {})) as Map,
  );
  late final original = jsonEncode(config);
  Map<String, dynamic> get config => {
    'timezone': timezone.text.trim(),
    'week': week,
  };
  bool busy = false, leaving = false;
  String? error;
  String operation = newOperationId(), previous = '';
  static const weekdays = [
    'Lunes',
    'Martes',
    'Miércoles',
    'Jueves',
    'Viernes',
    'Sábado',
    'Domingo',
  ];
  @override
  void dispose() {
    timezone.dispose();
    super.dispose();
  }

  Future<void> exit() async {
    if (busy || leaving) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (c) => const DecisionDialog(
        title: Text('Cambios sin guardar'),
        content: Text('¿Salir sin guardar los horarios?'),
        kind: DecisionKind.discard,
        cancel: 'Seguir editando',
        accept: 'Salir sin guardar',
      ),
    );
    if (discard == true && mounted) {
      setState(() => leaving = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    }
  }

  Future<void> pick(String day, String key) async {
    final entry = Map<String, dynamic>.from(week[day] as Map);
    final raw = entry[key] as String?;
    final parts = raw?.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: parts == null
          ? const TimeOfDay(hour: 9, minute: 0)
          : TimeOfDay(hour: int.parse(parts[0]), minute: int.parse(parts[1])),
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        entry[key] =
            '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
        week[day] = entry;
      });
    }
  }

  Future<void> save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final value = jsonEncode(config);
      if (previous != value) {
        operation = newOperationId();
        previous = value;
      }
      await widget.repository.saveBookingHours(
        widget.clinic,
        config,
        widget.initial['revision'] as int? ?? 0,
        operation,
      );
      if (!mounted) return;
      setState(() => leaving = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context, true);
      });
    } catch (e) {
      if (mounted) setState(() => error = operationError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: leaving || (!busy && jsonEncode(config) == original),
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) exit();
    },
    child: Scaffold(
      appBar: AppBar(title: const Text('Horario de atención')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const VetNotice(
            icon: VetIcons.clock,
            text:
                'Define por separado cuándo abre el local y cuándo se brindan servicios. Los espacios de agenda se calculan dentro del horario de servicios, por responsable.',
          ),
          const SizedBox(height: 12),
          TextField(
            controller: timezone,
            enabled: !busy,
            decoration: const InputDecoration(
              labelText: 'Zona horaria de la clínica',
              hintText: 'America/Mexico_City',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          for (var i = 1; i <= 7; i++)
            ClinicalRecordCard(
              accent: week.containsKey('$i') ? VetColors.brandSky : null,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(weekdays[i - 1], style: context.recordTitle),
                      subtitle: Text(
                        week.containsKey('$i')
                            ? 'Con atención'
                            : 'Sin servicios',
                      ),
                      value: week.containsKey('$i'),
                      onChanged: busy
                          ? null
                          : (on) => setState(() {
                              if (on) {
                                week['$i'] = <String, dynamic>{};
                              } else {
                                week.remove('$i');
                              }
                            }),
                    ),
                    if (week.containsKey('$i'))
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final field in [
                            ('open', 'Apertura'),
                            ('close', 'Cierre'),
                            ('start', 'Inicio de servicios'),
                            ('end', 'Fin de servicios'),
                          ])
                            OutlinedButton(
                              onPressed: busy
                                  ? null
                                  : () => pick('$i', field.$1),
                              child: Text(
                                '${field.$2}: ${(week['$i'] as Map)[field.$1] ?? 'Elegir'}',
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          const Text(
            'Sin fin previsto, la cita reserva una hora. Los horarios previstos no finalizan servicios automáticamente. Cambiar estos horarios conserva las citas que ya estaban registradas.',
          ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(busy ? 'Guardando…' : 'Guardar horario compartido'),
          ),
        ],
      ),
    ),
  );
}
