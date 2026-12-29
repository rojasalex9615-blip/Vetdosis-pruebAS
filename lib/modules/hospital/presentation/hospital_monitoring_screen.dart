import '../../../core/widgets/neu_depth_action.dart';
import '../../../core/widgets/workspace_panel.dart';
import '../../../vet_ui/clinical_panel.dart';
import '../../../vet_ui/vet_format.dart';
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../auth/domain/clinic_membership.dart';
import '../../patients/presentation/patient_view_model.dart'
    show newOperationId;
import '../domain/hospital_models.dart';
import '../domain/hospital_monitoring_ledger.dart';

typedef MonitoringRows = Future<List<Map<String, dynamic>>> Function();
typedef MonitoringWrite =
    Future<void> Function(Map<String, dynamic> payload, String operationId);

/// Patient and stay scoped descriptive capture. The supplied callbacks must
/// recheck authorization on every read and write; this screen never queues
/// clinical data offline.
class HospitalMonitoringScreen extends StatefulWidget {
  const HospitalMonitoringScreen({
    super.key,
    required this.stay,
    required this.member,
    required this.loadRows,
    required this.append,
    required this.contextIsCurrent,
    this.canWrite = false,
  });

  final HospitalStay stay;
  final ClinicMembership member;
  final MonitoringRows loadRows;
  final MonitoringWrite append;
  final bool Function() contextIsCurrent;
  final bool canWrite;

  @override
  State<HospitalMonitoringScreen> createState() =>
      _HospitalMonitoringScreenState();
}

enum _EntryKind { observation, fluid, device }

String fluidLabel(FluidCategory category) => switch (category) {
  FluidCategory.infusion => 'Infusión',
  FluidCategory.medication => 'Medicamento',
  FluidCategory.flush => 'Lavado',
  FluidCategory.enteral => 'Alimentación enteral',
  FluidCategory.oral => 'Ingreso oral',
  FluidCategory.urine => 'Orina',
  FluidCategory.vomit => 'Vómito',
  FluidCategory.diarrhea => 'Diarrea',
  FluidCategory.drainage => 'Drenaje',
  FluidCategory.gastricResidual => 'Residual gástrico (observación)',
  FluidCategory.other => 'Otro (observación)',
};

class _HospitalMonitoringScreenState extends State<HospitalMonitoringScreen> {
  final value = TextEditingController();
  final unit = TextEditingController();
  final volume = TextEditingController();
  final device = TextEditingController();
  final tvi = TextEditingController();
  final vtbi = TextEditingController();
  final methodDescription = TextEditingController();
  final notes = TextEditingController();

  _EntryKind kind = _EntryKind.observation;
  HospitalDatumStatus status = HospitalDatumStatus.measured;
  FluidCategory category = FluidCategory.infusion;
  String parameterId = 'T19-01';
  String? methodId;
  DateTime? observedAt;
  DateTime? attemptAt;
  Map<String, dynamic>? pendingPayload;
  String? pendingSignature;
  String? pendingOperation;
  List<Map<String, dynamic>> rows = const [];
  bool busy = false;
  bool uncertain = false;
  String? error;

  bool get current =>
      widget.contextIsCurrent() &&
      widget.stay.clinicId == widget.member.clinicId;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    for (final controller in [
      value,
      unit,
      volume,
      device,
      tvi,
      vtbi,
      methodDescription,
      notes,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  void changed() {
    if (uncertain) return;
    pendingPayload = null;
    pendingSignature = null;
    pendingOperation = null;
    attemptAt = null;
  }

  Future<void> chooseTime() async {
    final now = DateTime.now();
    final local = observedAt?.toLocal() ?? now;
    final day = await showDatePicker(
      context: context,
      initialDate: local,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(local),
    );
    if (time == null || !mounted) return;
    final selected = DateTime(
      day.year,
      day.month,
      day.day,
      time.hour,
      time.minute,
    );
    if (selected.isAfter(DateTime.now())) {
      setState(() => error = 'La hora observada no puede estar en el futuro.');
      return;
    }
    setState(() {
      changed();
      observedAt = selected.toUtc();
    });
  }

  Future<void> refresh() async {
    if (!current || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final loaded = await widget.loadRows();
      if (!mounted || !current) return;
      setState(() => rows = loaded);
    } catch (_) {
      if (mounted) setState(() => error = 'No se pudo consultar la bitácora.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  double? decimal(TextEditingController controller) {
    final raw = controller.text.trim().replaceAll(',', '.');
    if (raw.isEmpty) return null;
    return double.tryParse(raw);
  }

  String? optional(TextEditingController controller) {
    final text = controller.text.trim();
    return text.isEmpty ? null : text;
  }

  Map<String, dynamic> draft(DateTime time) {
    final method = methodId;
    final description = optional(methodDescription);
    final note = optional(notes);
    if (kind == _EntryKind.observation) {
      final observation = HospitalMonitoringObservation(
        clinicId: widget.member.clinicId,
        stayId: widget.stay.id,
        patientId: widget.stay.patientId,
        observedAt: time,
        parameterId: parameterId,
        status: status,
        value: status == HospitalDatumStatus.absent ? null : optional(value),
        unit: status == HospitalDatumStatus.absent ? null : optional(unit),
        collectionMethodId: method,
        methodDescription: description,
      );
      return {
        'kind': 'observation',
        'code': observation.parameterId,
        'status': observation.status.name,
        'observed_at': time.toIso8601String(),
        'value': ?observation.value,
        'unit': ?observation.unit,
        'method_code': ?method,
        'method_description': ?description,
        'notes': ?note,
      };
    }
    if (kind == _EntryKind.fluid) {
      final movement = HospitalFluidMovement(
        clinicId: widget.member.clinicId,
        stayId: widget.stay.id,
        patientId: widget.stay.patientId,
        observedAt: time,
        category: category,
        status: status,
        volumeMl: status == HospitalDatumStatus.absent ? null : decimal(volume),
        collectionMethodId: method,
        methodDescription: description,
        deviceId: optional(device),
      );
      return {
        'kind': 'fluid',
        'code': movement.category.name,
        'status': movement.status.name,
        'observed_at': time.toIso8601String(),
        'volume_ml': ?(movement.volumeMl == null
            ? null
            : volume.text.trim().replaceAll(',', '.')),
        'method_code': ?method,
        'method_description': ?description,
        'device_id': ?movement.deviceId,
        'notes': ?note,
      };
    }
    final reading = HospitalDeviceVolumes(
      clinicId: widget.member.clinicId,
      stayId: widget.stay.id,
      patientId: widget.stay.patientId,
      deviceId: device.text.trim(),
      observedAt: time,
      tviMl: decimal(tvi),
      vtbiMl: decimal(vtbi),
    );
    return {
      'kind': 'device_volumes',
      'code': 'device_volumes',
      'observed_at': time.toIso8601String(),
      'device_id': reading.deviceId,
      'tvi_ml': ?(reading.tviMl == null
          ? null
          : tvi.text.trim().replaceAll(',', '.')),
      'vtbi_ml': ?(reading.vtbiMl == null
          ? null
          : vtbi.text.trim().replaceAll(',', '.')),
      'notes': ?note,
    };
  }

  Future<void> save() async {
    if (busy || !current || !widget.canWrite) {
      return;
    }
    var sent = false;
    try {
      if (!uncertain) {
        final time = attemptAt ?? observedAt ?? DateTime.now().toUtc();
        final payload = draft(time);
        final signature = jsonEncode(payload);
        if (signature != pendingSignature) {
          pendingPayload = payload;
          pendingSignature = signature;
          pendingOperation = newOperationId();
          attemptAt = time;
        }
      }
      setState(() {
        busy = true;
        error = null;
      });
      sent = true;
      await widget.append(pendingPayload!, pendingOperation!);
      if (!mounted || !current) return;
      uncertain = false;
      changed();
      observedAt = null;
      for (final controller in [
        value,
        unit,
        volume,
        device,
        tvi,
        vtbi,
        methodDescription,
        notes,
      ]) {
        controller.clear();
      }
      setState(() => status = HospitalDatumStatus.measured);
    } on FormatException catch (e) {
      if (mounted) {
        setState(() => error = e.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          uncertain = sent;
          error = sent
              ? 'Guardado incierto. Reintenta el mismo registro; la edición está bloqueada.'
              : 'No se pudo preparar el registro. Revisa los datos.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
    if (mounted && error == null) await refresh();
  }

  Widget field(
    TextEditingController controller,
    String label, {
    String? hint,
    bool enabled = true,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextField(
      controller: controller,
      enabled: enabled && widget.canWrite && current && !busy && !uncertain,
      onChanged: (_) => changed(),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final parameters = hospitalMonitoringReferences
        .where((r) => r.type == MonitoringReferenceType.parameter)
        .toList();
    final methods = hospitalMonitoringReferences
        .where((r) => r.type == MonitoringReferenceType.collectionMethod)
        .toList();
    final absent = status == HospitalDatumStatus.absent;
    final theme = Theme.of(context);
    final neu =
        theme.extension<WorkspaceStyle>()?.neumorphic == true &&
        !MediaQuery.highContrastOf(context);
    final lilac = theme.brightness == Brightness.dark
        ? const Color(0xffc6afff)
        : const Color(0xff6541a1);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Monitorización y balance',
          maxLines: 2,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ClinicalPanel(
            '${widget.stay.patientName} · ${widget.stay.species}',
            Icons.pets,
            accent: neu ? theme.colorScheme.primary : null,
            children: [
              Text('Jaula: ${widget.stay.cageLabel}'),
              const SizedBox(height: 8),
              const Text(
                'Referencia documental AAHA 2024, tablas 19–20. '
                'Cotejo técnico y validación clínica pendientes. '
                'Sin umbrales, frecuencias ni decisiones automáticas.',
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final option in _EntryKind.values)
                ChoiceChip(
                  selected: kind == option,
                  avatar: neu && kind != option
                      ? Icon(
                          switch (option) {
                            _EntryKind.observation =>
                              Icons.monitor_heart_outlined,
                            _EntryKind.fluid => Icons.water_drop_outlined,
                            _EntryKind.device =>
                              Icons.medical_services_outlined,
                          },
                          size: 18,
                          color: option == _EntryKind.fluid
                              ? theme.colorScheme.primary
                              : lilac,
                        )
                      : null,

                  label: Text(switch (option) {
                    _EntryKind.observation => 'Observación',
                    _EntryKind.fluid => 'Líquidos',
                    _EntryKind.device => 'Dispositivo',
                  }),
                  onSelected: busy || uncertain || !widget.canWrite || !current
                      ? null
                      : (_) {
                          if (kind != option) {
                            setState(() {
                              kind = option;
                              changed();
                            });
                          }
                        },
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (kind == _EntryKind.observation)
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: parameterId,
              decoration: const InputDecoration(labelText: 'Parámetro T19'),
              items: [
                for (final ref in parameters)
                  DropdownMenuItem(value: ref.id, child: Text(ref.label)),
              ],
              onChanged: busy || uncertain || !widget.canWrite || !current
                  ? null
                  : (selected) => setState(() {
                      parameterId = selected ?? parameterId;
                      changed();
                    }),
            ),
          if (kind == _EntryKind.fluid)
            DropdownButtonFormField<FluidCategory>(
              isExpanded: true,
              initialValue: category,
              decoration: const InputDecoration(
                labelText: 'Movimiento de líquido',
              ),
              items: [
                for (final item in FluidCategory.values)
                  DropdownMenuItem(value: item, child: Text(fluidLabel(item))),
              ],
              onChanged: busy || uncertain || !widget.canWrite || !current
                  ? null
                  : (selected) => setState(() {
                      category = selected ?? category;
                      changed();
                    }),
            ),
          if (kind != _EntryKind.device) ...[
            const SizedBox(height: 16),
            DropdownButtonFormField<HospitalDatumStatus>(
              isExpanded: true,
              initialValue: status,
              decoration: const InputDecoration(labelText: 'Estado del dato'),
              items: const [
                DropdownMenuItem(
                  value: HospitalDatumStatus.measured,
                  child: Text('Medido'),
                ),
                DropdownMenuItem(
                  value: HospitalDatumStatus.estimated,
                  child: Text('Estimado'),
                ),
                DropdownMenuItem(
                  value: HospitalDatumStatus.absent,
                  child: Text('Dato ausente'),
                ),
              ],
              onChanged: busy || uncertain || !widget.canWrite || !current
                  ? null
                  : (selected) => setState(() {
                      status = selected ?? status;
                      changed();
                    }),
            ),
            if (kind == _EntryKind.observation) ...[
              field(value, 'Valor observado', enabled: !absent),
              field(unit, 'Unidad, si consta en la medición', enabled: !absent),
            ] else
              field(volume, 'Volumen (mL)', enabled: !absent),
            const SizedBox(height: 16),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              initialValue: methodId,
              decoration: const InputDecoration(
                labelText: 'Método T20 (opcional)',
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Sin método especificado'),
                ),
                for (final ref in methods)
                  DropdownMenuItem<String?>(
                    value: ref.id,
                    child: Text(ref.label),
                  ),
              ],
              onChanged: busy || uncertain || !widget.canWrite || !current
                  ? null
                  : (selected) => setState(() {
                      methodId = selected;
                      changed();
                    }),
            ),
            field(methodDescription, 'Descripción del método (opcional)'),
          ],
          if (kind != _EntryKind.observation)
            field(
              device,
              'Identificador de dispositivo o catéter${kind == _EntryKind.device ? '' : ' (opcional)'}',
            ),
          if (kind == _EntryKind.device) ...[
            field(tvi, 'TVI (mL)', hint: 'Volumen total infundido'),
            field(vtbi, 'VTBI (mL)', hint: 'Volumen por infundir'),
          ],
          field(notes, 'Observaciones (opcional)'),
          const SizedBox(height: 12),
          NeuDepthAction(
            secondary: true,
            onPressed: busy || uncertain || !widget.canWrite || !current
                ? null
                : chooseTime,
            icon: const Icon(Icons.schedule),
            label: Text(
              observedAt == null
                  ? 'Hora observada: ahora (cambiar)'
                  : 'Hora observada: ${observedAt!.toLocal()}',
            ),
          ),
          const SizedBox(height: 12),
          if (kind == _EntryKind.fluid &&
              category == FluidCategory.gastricResidual)
            const Text(
              'El residual gástrico se registra como observación; '
              'no se suma automáticamente a las salidas.',
            ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          NeuDepthAction(
            icon: const Icon(Icons.save_outlined),
            onPressed: busy || !current || !widget.canWrite ? null : save,
            label: Text(
              busy
                  ? 'Guardando…'
                  : uncertain
                  ? 'Reintentar mismo registro'
                  : 'Guardar registro',
            ),
          ),
          const SizedBox(height: 20),
          ClinicalPanel(
            'Historial de la estancia',
            Icons.history,
            accent: neu ? lilac : null,
            children: [
              Row(
                children: [
                  if (rows.isEmpty && !busy)
                    const Expanded(child: Text('Todavía no hay registros.'))
                  else
                    const Spacer(),
                  IconButton(
                    tooltip: 'Actualizar',
                    onPressed: busy || !current ? null : refresh,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ],
          ),
          for (final row in rows)
            ListTile(
              title: Text('${row['kind'] ?? ''} · ${row['code'] ?? ''}'),
              subtitle: Text(
                '${VetFormat.dateTimeFromIso(row['observed_at'])} · '
                '${row['status'] ?? ''} · ${row['value'] ?? row['volume_ml'] ?? ''}'
                ' ${row['unit'] ?? ''}',
              ),
            ),
        ],
      ),
    );
  }
}
