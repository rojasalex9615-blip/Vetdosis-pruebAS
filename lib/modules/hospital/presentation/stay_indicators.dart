import 'package:flutter/material.dart';
import '../../../core/widgets/brand_progress.dart';
import '../../../core/widgets/workspace_panel.dart' show WorkspaceStyle;
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_format.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_theme.dart';
import '../../forms/clinical/clinical_models.dart';
import '../../forms/clinical/clinical_repository.dart';
import '../../forms/clinical/clinical_view_model.dart';
import '../domain/hospital_models.dart';

/// A single observation, never a composite of readings from different times.
typedef StayVitals = ({DateTime at, Map<String, String> values});

Future<StayVitals?> readStayVitals({
  required ClinicalRepository repository,
  required HospitalStay stay,
  required bool Function() current,
  required DateTime now,
}) async {
  void check() {
    if (!current()) throw StateError('inactive_stay');
  }

  check();
  final clinic = stay.clinicId;
  if (repository is! ClinicalPermissionRepository) {
    throw StateError('clinical_permissions_required');
  }
  final permissions = repository as ClinicalPermissionRepository;
  final contract = await permissions.workspace(clinic, null);
  check();
  if (contract == null || contract['can_read'] != true) {
    throw StateError('clinical_read_denied');
  }
  final gate = ClinicalViewModel(repository, clinic, stay.patientId);
  try {
    gate.validateWorkspace(contract, null);
  } finally {
    gate.dispose();
  }
  final cases = await repository.cases(clinic, stay.patientId);
  check();
  StayVitals? latest;
  DateTime? recorded;
  void verify(ClinicalCase c) {
    if (c.data['clinic_id'] != clinic ||
        c.patientId != stay.patientId ||
        c.id.isEmpty) {
      throw StateError('wrong_patient');
    }
  }

  for (final c in cases) {
    verify(c);
    final bundle = await repository.bundle(c.id);
    check();
    verify(bundle.caseData);
    if (bundle.caseData.id != c.id) throw StateError('wrong_case');
    for (final row in bundle.vitals) {
      if (row['clinic_id'] != clinic || row['case_id'] != c.id) {
        throw StateError('wrong_vitals');
      }
      final at = DateTime.parse(row['observed_at'] as String);
      final created = DateTime.parse(row['created_at'] as String);
      if (!at.isUtc || !created.isUtc) {
        throw const FormatException('missing_timezone');
      }
      if (at.isBefore(stay.admittedAt) || at.isAfter(now)) continue;
      if (latest != null &&
          (at.isBefore(latest.at) ||
              (at == latest.at && !created.isAfter(recorded!)))) {
        continue;
      }
      final values = <String, String>{};
      for (final key in ['fc', 'fr', 'temperature']) {
        if (row[key] == null) continue;
        final value = clinicalNumber(row[key].toString(), key);
        if (num.parse(value) <= 0) throw const FormatException('invalid_vital');
        values[key] = value.contains('.')
            ? value.replaceFirst(RegExp(r'\.?0+$'), '')
            : value;
      }
      if (values.isNotEmpty) {
        latest = (at: at, values: values);
        recorded = created;
      }
    }
  }
  return latest;
}

class StayIndicators extends StatefulWidget {
  const StayIndicators({
    super.key,
    required this.tasks,
    required this.day,
    this.load,
    this.monitor,
    this.expanded = false,
    this.onExpansion,
  });
  final List<HospitalTask> tasks;
  final DateTime day;
  final Future<StayVitals?> Function()? load;
  final VoidCallback? monitor;
  final bool expanded;
  final ValueChanged<bool>? onExpansion;
  @override
  State<StayIndicators> createState() => _StayIndicatorsState();
}

class _StayIndicatorsState extends State<StayIndicators> {
  Future<StayVitals?>? request;
  @override
  void initState() {
    super.initState();
    if (widget.expanded) request = widget.load?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final done = widget.tasks
        .where((t) => t.state == HospitalTaskState.done)
        .length;
    final total = widget.tasks
        .where((t) => t.state != HospitalTaskState.cancelled)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (total > 0) ...[
          const SizedBox(height: 10),
          Text(
            'Tareas realizadas · ${VetFormat.date(widget.day)}',
            style: theme.textTheme.labelMedium,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child:
                    theme.extension<WorkspaceStyle>()?.neumorphic == true &&
                        !MediaQuery.highContrastOf(context)
                    ? Semantics(
                        label: 'Tareas realizadas, sin canceladas',
                        value: '$done de $total',
                        excludeSemantics: true,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: done / total),
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 420),
                          curve: Curves.easeOut,
                          builder: (_, fraction, _) =>
                              BrandProgressBar(value: fraction, compact: true),
                        ),
                      )
                    : LinearProgressIndicator(
                        value: done / total,
                        minHeight: 7,
                        borderRadius: BorderRadius.circular(8),
                        semanticsLabel: 'Tareas realizadas, sin canceladas',
                      ),
              ),
              const SizedBox(width: 10),
              Text('$done de $total', style: theme.textTheme.labelLarge),
            ],
          ),
        ],
        if (widget.load != null && request != null)
          FutureBuilder<StayVitals?>(
            future: request,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Text('Consultando signos…');
              }
              if (snapshot.hasError) {
                return const Text('No se pudieron consultar los signos.');
              }
              final data = snapshot.data;
              if (data == null) {
                return const Text(
                  'Sin tomas de FC, FR o temperatura desde el ingreso.',
                );
              }
              return _Readings(data);
            },
          ),
        if (widget.load != null || widget.monitor != null)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              if (widget.load != null)
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      request = request == null ? widget.load!() : null;
                    });
                    widget.onExpansion?.call(request != null);
                  },
                  icon: const Icon(Icons.monitor_heart_outlined, size: 18),
                  label: Text(
                    request == null ? 'Ver signos vitales' : 'Ocultar signos',
                  ),
                ),
              if (widget.monitor != null)
                TextButton.icon(
                  onPressed: widget.monitor,
                  icon: const Icon(VetIcons.heartPulse),
                  label: const Text('Monitorización y balance'),
                ),
            ],
          ),
      ],
    );
  }
}

class _Readings extends StatelessWidget {
  const _Readings(this.data);
  final StayVitals data;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(
          'Última toma · ${VetFormat.dateTimeFromIso(data.at.toIso8601String())}',
          style: theme.textTheme.labelMedium,
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, bounds) {
            final stacked =
                bounds.maxWidth < 220 ||
                MediaQuery.textScalerOf(context).scale(14) > 18;
            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final (key, label, icon, color) in [
                  ('fc', 'FC', VetIcons.heartPulse, VetColors.pink),
                  ('fr', 'FR', VetIcons.waves, VetColors.brandAqua),
                  (
                    'temperature',
                    'Temp.',
                    VetIcons.thermometer,
                    VetColors.lilac,
                  ),
                ])
                  SizedBox(
                    width: stacked
                        ? bounds.maxWidth
                        : (bounds.maxWidth - 12) / 3,
                    child: VetCard(
                      radius: 15,
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 4,
                      ),
                      child: Column(
                        children: [
                          _VitalIcon(icon, color),
                          const SizedBox(height: 3),
                          Text(
                            stacked ? observationNames[key]! : label,
                            style: theme.textTheme.labelMedium,
                            textAlign: TextAlign.center,
                          ),
                          if (data.values[key] case final value?) ...[
                            Text(
                              value,
                              style: theme.textTheme.titleMedium,
                              textAlign: TextAlign.center,
                            ),
                            Text(
                              observationUnits[key]!,
                              style: theme.textTheme.bodySmall,
                            ),
                          ] else
                            const Text(
                              '—',
                              semanticsLabel: 'Sin dato en esta toma',
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        if (data.values.length < 3)
          Text('— Sin dato en esta toma', style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _VitalIcon extends StatelessWidget {
  const _VitalIcon(this.icon, this.accent);
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final glyph = VetBareIcon(icon: icon, accent: accent, size: 20, glow: true);
    if (MediaQuery.highContrastOf(context) ||
        theme.extension<WorkspaceStyle>()?.neumorphic != true) {
      return glyph;
    }
    final dark = theme.brightness == Brightness.dark;
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: Colors.white.withValues(alpha: dark ? .28 : .85),
        ),
        gradient: RadialGradient(
          center: const Alignment(.45, .55),
          radius: .86,
          colors: [
            accent.withValues(alpha: dark ? .35 : .23),
            accent.withValues(alpha: .09),
            Colors.white.withValues(alpha: dark ? .16 : .8),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: dark ? .38 : .23),
            blurRadius: 14,
            spreadRadius: 1,
            blurStyle: BlurStyle.outer,
          ),
        ],
      ),
      child: glyph,
    );
  }
}
