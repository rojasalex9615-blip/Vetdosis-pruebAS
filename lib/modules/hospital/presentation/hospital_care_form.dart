import '../../../vet_ui/clinical_panel.dart';
import 'dart:async';
import '../../auth/domain/clinic_membership.dart';
import '../data/hospital_draft_store.dart';
import 'hospital_care_draft_controller.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../../core/presentation/unsaved_form_scope.dart';
import '../../patients/presentation/patient_view_model.dart';
import '../domain/hospital_care.dart';
import '../domain/hospital_models.dart';
import '../../../vet_ui/vet_icons.dart';

class HospitalCareForm extends StatefulWidget {
  const HospitalCareForm({
    super.key,
    required this.stay,
    required this.kind,
    required this.reviewTypes,
    required this.save,
    this.now,
    this.draftStore,
    this.member,
    this.isCurrent,
    this.sessionChanges,
  });

  final HospitalStay stay;
  final HospitalCareKind kind;
  final List<HospitalReviewType> reviewTypes;
  final DateTime Function()? now;
  final HospitalDraftStore? draftStore;
  final ClinicMembership? member;
  final bool Function()? isCurrent;
  final Listenable? sessionChanges;
  final Future<bool> Function(
    String procedure,
    HospitalCareDraft draft,
    List<DateTime> times,
    int delay,
    String operation,
  )
  save;

  @override
  State<HospitalCareForm> createState() => _HospitalCareFormState();
}

class _HospitalCareFormState extends State<HospitalCareForm>
    with WidgetsBindingObserver {
  final exit = FormExitController();
  final food = TextEditingController();
  final portion = TextEditingController();
  final device = TextEditingController();
  final instructions = TextEditingController();
  final delay = TextEditingController();
  final minutes = <int>[];
  DateTimeRange? dates;
  String? procedure, unit, error, attempted;
  String operation = newOperationId();
  bool busy = false, reviewed = false;
  late final HospitalCareDraftController drafts;
  late final (String, String, String, HospitalCareKind) bound;
  bool recovering = false,
      localReady = false,
      hidden = false,
      invalidated = false;
  bool remoteConfirmed = false, legacyReview = false;
  String? localError;
  bool get current {
    final owner = widget.draftStore?.member;
    final member = widget.member ?? owner;
    return !invalidated &&
        (widget.isCurrent?.call() ?? true) &&
        bound ==
            (
              widget.stay.id,
              widget.stay.patientId,
              widget.stay.clinicId,
              widget.kind,
            ) &&
        (owner == null ||
            (owner.userId == member?.userId &&
                owner.clinicId == member?.clinicId &&
                owner.role == member?.role &&
                widget.stay.clinicId == owner.clinicId));
  }

  bool get locked =>
      busy ||
      recovering ||
      !current ||
      remoteConfirmed ||
      (widget.draftStore != null && !localReady);

  @override
  void initState() {
    super.initState();
    bound = (
      widget.stay.id,
      widget.stay.patientId,
      widget.stay.clinicId,
      widget.kind,
    );
    drafts = HospitalCareDraftController(
      store: widget.draftStore,
      stay: widget.stay,
      draftType: 'care-${widget.kind.name}',
      isCurrent: () => current,
      onError: localFailure,
    );
    widget.sessionChanges?.addListener(accessChanged);
    WidgetsBinding.instance.addObserver(this);
    if (widget.draftStore == null) {
      localReady = true;
    } else {
      restore();
    }
  }

  @override
  void didUpdateWidget(covariant HospitalCareForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionChanges != widget.sessionChanges) {
      oldWidget.sessionChanges?.removeListener(accessChanged);
      widget.sessionChanges?.addListener(accessChanged);
    }
    if (!current) invalidated = true;
  }

  void accessChanged() {
    if (mounted && !current) setState(() => invalidated = true);
  }

  void localFailure() {
    if (mounted && current) {
      setState(
        () => localError =
            'No se pudo guardar el borrador cifrado. Conserva esta pantalla y reintenta antes de salir.',
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    setState(() => hidden = state != AppLifecycleState.resumed);
    if (hidden && localReady && current) {
      unawaited(
        drafts.flush().catchError((Object _) {
          localFailure();
        }),
      );
    }
  }

  Future<void> restore() async {
    if (!current || recovering) return;
    setState(() {
      recovering = true;
      localError = null;
    });
    try {
      final data = await drafts.load();
      if (!mounted || !current) return;
      if (data != null && !dirty) {
        // Parse the complete snapshot before changing any visible field.
        final text = <String, String>{
          for (final key in [
            'food',
            'portion',
            'device',
            'instructions',
            'delay',
          ])
            key: data[key] as String? ?? '',
        };
        final candidate = data['procedure'] as String?;
        final savedUnit = data['unit'] as String?;
        final savedMinutes = List<int>.from(data['minutes'] as List? ?? []);
        if (savedMinutes.any((m) => m < 0 || m >= 1440)) {
          throw const FormatException('Invalid time');
        }
        final savedDates = data['dates'];
        final restoredDates = savedDates is Map
            ? DateTimeRange(
                start: DateTime.parse(savedDates['start'] as String),
                end: DateTime.parse(savedDates['end'] as String),
              )
            : null;
        final savedOperation = data['operation'] as String?;
        final savedAttempt = data['attempted_fingerprint'] as String?;
        food.text = text['food']!;
        portion.text = text['portion']!;
        device.text = text['device']!;
        instructions.text = text['instructions']!;
        delay.text = text['delay']!;
        procedure = widget.reviewTypes.any((t) => t.id == candidate)
            ? candidate
            : null;
        unit = const {'g', 'ml', 'porción'}.contains(savedUnit)
            ? savedUnit
            : null;
        minutes
          ..clear()
          ..addAll(savedMinutes);
        dates = restoredDates;
        operation = savedOperation ?? operation;
        attempted = savedAttempt;
        remoteConfirmed = data['confirmed'] == true;
        legacyReview = savedOperation == null || data['legacy_review'] == true;
        reviewed = false;
      }
      localReady = true;
    } catch (_) {
      if (mounted && current) {
        localReady = false;
        localError =
            'No se pudo recuperar el borrador cifrado. Reintenta antes de guardar o salir.';
      }
    } finally {
      if (mounted) setState(() => recovering = false);
    }
  }

  Map<String, Object?> snapshot() => {
    'food': food.text,
    'portion': portion.text,
    'device': device.text,
    'instructions': instructions.text,
    'delay': delay.text,
    'procedure': procedure,
    'unit': unit,
    'minutes': List<int>.of(minutes),
    'dates': dates == null
        ? null
        : {
            'start': dates!.start.toIso8601String(),
            'end': dates!.end.toIso8601String(),
          },
    'operation': operation,
    'attempted_fingerprint': attempted,
    'attempted': attempted != null,
    'confirmed': remoteConfirmed,
    'legacy_review': legacyReview,
    'savedAt': now.toUtc().toIso8601String(),
  };

  Future<bool> preserveBeforeExit() async {
    if (!current || !localReady || busy) return false;
    setState(() => busy = true);
    try {
      if (remoteConfirmed) {
        await drafts.confirm(snapshot());
      } else {
        await drafts.persistNow(snapshot());
      }
      return current;
    } catch (_) {
      localFailure();
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  DateTime get now => widget.now?.call() ?? DateTime.now();
  bool get feeding => widget.kind == HospitalCareKind.feeding;
  bool get dirty =>
      dates != null ||
      minutes.isNotEmpty ||
      procedure != null ||
      unit != null ||
      reviewed ||
      [
        food,
        portion,
        device,
        instructions,
        delay,
      ].any((c) => c.text.isNotEmpty);

  @override
  void dispose() {
    widget.sessionChanges?.removeListener(accessChanged);
    WidgetsBinding.instance.removeObserver(this);
    drafts.dispose();
    exit.dispose();
    for (final c in [food, portion, device, instructions, delay]) {
      c.dispose();
    }
    super.dispose();
  }

  void changed() => setState(() {
    reviewed = false;
    error = null;
    if (localReady) drafts.scheduleSave(snapshot);
  });

  List<DateTime> schedule() {
    if (dates == null) {
      throw const FormatException('Selecciona la primera y última fecha.');
    }
    return dailyCareSchedule(
      firstDay: dates!.start,
      lastDay: dates!.end,
      minutesOfDay: minutes,
      now: now,
    );
  }

  Future<void> chooseDates() async {
    final today = DateTime(now.year, now.month, now.day);
    final selected = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
      initialDateRange: dates,
      helpText: 'Fechas de la orden (máximo 31 días)',
    );
    if (!mounted || selected == null) return;
    setState(() => dates = selected);
    changed();
  }

  Future<void> addTime() async {
    final selected = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(now),
    );
    if (!mounted || selected == null) return;
    final minute = selected.hour * 60 + selected.minute;
    if (minutes.contains(minute)) {
      setState(() => error = 'Ese horario ya está en la orden.');
      return;
    }
    setState(() {
      minutes.add(minute);
      minutes.sort();
    });
    changed();
  }

  /// Saves reviewed care, retaining the operation ID for identical retries.
  ///
  /// Changed payloads get a new operation ID. Closes on success; validation,
  /// callback errors, and a false result are shown in the form.
  Future<void> save() async {
    if (busy || recovering || !current) return;
    if (widget.draftStore != null && !localReady) {
      setState(() => localError = 'Recupera el borrador antes de guardar.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (remoteConfirmed) {
        await drafts.confirm(snapshot());
        if (mounted && current) exit.close(context);
        return;
      }
      if (!reviewed) {
        throw const FormatException(
          'Revisa paciente, indicaciones y horarios antes de guardar.',
        );
      }
      if (!widget.reviewTypes.any((t) => t.id == procedure)) {
        throw const FormatException(
          'Selecciona el tipo de procedimiento configurado por la clínica.',
        );
      }
      final draft = HospitalCareDraft(
        kind: widget.kind,
        food: food.text,
        portion: portion.text,
        unit: unit ?? '',
        device: device.text,
        instructions: instructions.text,
      );
      final times = schedule();
      final escalation = int.tryParse(delay.text.trim());
      if (escalation == null || escalation < 1 || escalation > 120) {
        throw const FormatException(
          'Indica entre 1 y 120 minutos para el aviso de retraso.',
        );
      }
      final fingerprint = jsonEncode([
        procedure,
        draft.label,
        draft.details,
        times.map((t) => t.toIso8601String()).toList(),
        escalation,
      ]);
      if (attempted != null && attempted != fingerprint) {
        operation = newOperationId();
      }
      attempted = fingerprint;
      await drafts.persistNow(snapshot());
      if (!mounted || !current) return;
      final ok = await widget.save(
        procedure!,
        draft,
        times,
        escalation,
        operation,
      );
      if (!mounted || !current) return;
      if (ok) {
        remoteConfirmed = true;
        try {
          await drafts.confirm(snapshot());
        } catch (_) {
          if (mounted && current) {
            setState(
              () => error =
                  'La orden se confirmó en el servidor. Falta limpiar el borrador local; finaliza sin reenviar.',
            );
          }
          return;
        }
        if (mounted && current) exit.close(context);
      } else {
        setState(
          () => error =
              'No se pudo guardar. Actualiza la hoja y revisa si la orden ya aparece antes de repetirla.',
        );
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message.toString());
    } catch (_) {
      if (mounted) {
        setState(
          () => error =
              'No se pudo confirmar el guardado. Actualiza la hoja antes de repetirlo.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String dateLabel(DateTime d) => d.toIso8601String().substring(0, 10);
  String timeLabel(int minute) =>
      '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';

  Widget field(
    TextEditingController controller,
    String label, {
    int lines = 1,
    int? maxLength,
    bool number = false,
  }) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: TextField(
      controller: controller,
      enabled: !locked,
      maxLines: lines,
      maxLength: maxLength,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : null,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => changed(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!current || hidden) {
      return Scaffold(
        appBar: AppBar(title: const Text('Cuidados hospitalarios')),
        body: const Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'Verifica tu sesión y vuelve a abrir el formulario desde la clínica.',
          ),
        ),
      );
    }
    List<DateTime> times = [];
    String? scheduleNotice;
    if (dates != null && minutes.isNotEmpty) {
      try {
        times = schedule();
      } on FormatException catch (e) {
        scheduleNotice = e.message.toString();
      }
    }
    return UnsavedFormScope(
      controller: exit,
      dirty: dirty,
      busy: busy || recovering,
      beforeLeave: widget.draftStore == null ? null : preserveBeforeExit,
      leaveDescription: widget.draftStore == null
          ? null
          : 'Se conservará un borrador cifrado en este dispositivo. Salir no envía la orden al servidor.',
      leaveLabel: widget.draftStore == null
          ? null
          : 'Salir y conservar borrador',
      child: Scaffold(
        appBar: AppBar(title: Text(widget.kind.title)),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (recovering) const Text('Recuperando borrador cifrado…'),
            if (drafts.restored && localReady)
              const Text(
                'Borrador local recuperado. Revisa los datos antes de guardar la orden.',
              ),
            if (legacyReview && !remoteConfirmed)
              const Text(
                'Borrador anterior sin estado de envío. Comprueba en la hoja que la orden no exista antes de guardarla.',
              ),
            if (attempted != null && !remoteConfirmed)
              const Text(
                'Guardado con confirmación incierta. Comprueba la hoja antes de reintentar; se conserva la operación original.',
              ),
            if (remoteConfirmed)
              const Text('Orden confirmada. Solo falta la limpieza local.'),
            if (localError != null) ...[
              Text(localError!),
              TextButton(
                onPressed: busy || recovering ? null : restore,
                child: const Text('Reintentar recuperación local'),
              ),
            ],
            ClinicalPanel(
              '${widget.stay.patientName} · Jaula ${widget.stay.cageLabel}',
              Icons.pets,
              children: [
                const Text(
                  'Captura la indicación del profesional. Todos los días elegidos tendrán los mismos horarios; revisa la zona horaria del dispositivo.',
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: procedure,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Tipo de procedimiento',
                  ),
                  items: [
                    for (final type in widget.reviewTypes)
                      DropdownMenuItem(value: type.id, child: Text(type.name)),
                  ],
                  onChanged: locked
                      ? null
                      : (value) {
                          procedure = value;
                          changed();
                        },
                ),
                if (widget.reviewTypes.isEmpty)
                  const Text(
                    'No hay tipos activos. Solicita su configuración antes de programar cuidados.',
                  ),
                if (feeding) ...[
                  field(food, 'Alimento indicado', maxLength: 200),
                  field(portion, 'Porción por horario', number: true),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: unit,
                    decoration: const InputDecoration(
                      labelText: 'Unidad de la porción',
                    ),
                    items: [
                      for (final value in ['g', 'ml', 'porción'])
                        DropdownMenuItem(value: value, child: Text(value)),
                    ],
                    onChanged: locked
                        ? null
                        : (value) {
                            unit = value;
                            changed();
                          },
                  ),
                ] else
                  field(
                    device,
                    'Dispositivo / sitio a revisar o cambiar',
                    maxLength: 200,
                  ),
                field(
                  instructions,
                  feeding
                      ? 'Indicaciones de alimentación'
                      : 'Indicaciones del cuidado',
                  lines: 4,
                  maxLength: 3000,
                ),
              ],
            ),
            ClinicalPanel(
              'Programación diaria',
              Icons.calendar_month_outlined,
              children: [
                OutlinedButton.icon(
                  onPressed: locked ? null : chooseDates,
                  icon: const Icon(VetIcons.calendar),
                  label: Text(
                    dates == null
                        ? 'Elegir fechas'
                        : '${dateLabel(dates!.start)} a ${dateLabel(dates!.end)}',
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final minute in minutes)
                      InputChip(
                        label: Text(timeLabel(minute)),
                        onDeleted: busy
                            ? null
                            : () {
                                minutes.remove(minute);
                                changed();
                              },
                      ),
                  ],
                ),
                OutlinedButton.icon(
                  onPressed: locked ? null : addTime,
                  icon: const Icon(VetIcons.clock),
                  label: const Text('Añadir horario diario'),
                ),
                if (scheduleNotice != null)
                  Text(
                    scheduleNotice,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                if (times.isNotEmpty) ...[
                  Text(
                    '${times.length} cuidados programados. La orden termina el ${dateLabel(dates!.end)}; no se renueva automáticamente.',
                  ),
                  ExpansionTile(
                    title: const Text('Revisar todos los horarios'),
                    children: [
                      for (final time in times)
                        ListTile(
                          title: Text(
                            '${dateLabel(time.toLocal())} · ${timeLabel(time.toLocal().hour * 60 + time.toLocal().minute)}',
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                field(delay, 'Aviso de retraso tras (minutos)', number: true),
                const Text(
                  'El aviso no cambia la indicación ni avisa por sí solo a otro integrante del equipo.',
                ),
              ],
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                legacyReview
                    ? 'Revisé la hoja y comprobé que no existe esta orden, además de paciente, indicaciones y horarios.'
                    : 'Revisé paciente, indicaciones y todos los horarios.',
              ),
              value: reviewed,
              onChanged: locked
                  ? null
                  : (value) => setState(() => reviewed = value ?? false),
            ),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (busy) const LinearProgressIndicator(),
            FilledButton(
              onPressed:
                  busy ||
                      recovering ||
                      (widget.reviewTypes.isEmpty && !remoteConfirmed)
                  ? null
                  : save,
              child: Text(
                remoteConfirmed
                    ? 'Finalizar guardado confirmado'
                    : 'Guardar orden de cuidados',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
