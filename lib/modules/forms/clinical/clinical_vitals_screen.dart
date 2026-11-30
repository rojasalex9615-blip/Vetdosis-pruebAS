import 'dart:async';

import '../../../core/widgets/accent_glow.dart';
import '../../../vet_ui/vet_theme.dart';
import 'package:flutter/material.dart';

import '../../../core/widgets/neu_identity.dart';
import '../../calculations/data/reference_library_repository.dart';
import '../../calculations/presentation/reference_library_screen.dart';
import '../../auth/domain/clinic_membership.dart';
import '../../patients/presentation/patient_view_model.dart' show newOperationId;
import 'clinical_models.dart';
import 'clinical_repository.dart';
import 'vital_reference_catalog.dart';
import 'vital_reference_repository.dart';
import 'vitals_models.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';

/// Registro de constantes clinicas de un paciente hospitalizado.
class ClinicalVitalsScreen extends StatefulWidget {
  const ClinicalVitalsScreen({
    super.key,
    required this.repository,
    required this.member,
    required this.caseData,
    this.latestWeight,
    this.referenceCatalog,
    this.referenceLibrary,
    this.referenceRepository,
  });

  final ClinicalRepository repository;
  final ClinicMembership member;
  final ClinicalCase caseData;
  final String? latestWeight;
  final VitalReferenceCatalog? referenceCatalog;
  final ReferenceLibraryRepository? referenceLibrary;

  /// De dónde se cargan los rangos de referencia si no llegan ya armados.
  /// Nulo usa el catálogo incluido en el paquete.
  final VitalReferenceRepository? referenceRepository;

  @override
  State<ClinicalVitalsScreen> createState() => _ClinicalVitalsScreenState();
}

class _ClinicalVitalsScreenState extends State<ClinicalVitalsScreen> {
  final controllers = <String, TextEditingController>{
    for (final key in const [
      'fc',
      'fr',
      'temperature',
      'tllc',
      'bp_systolic',
      'bp_diastolic',
      'notes',
    ])
      key: TextEditingController(),
  };
  String? mucosaColor, mucosaHumidity;
  DateTime observedAt = DateTime.now();
  bool busy = false;
  String? error;

  /// El catálogo activo. Empieza con el que llega por parámetro (las pruebas
  /// lo inyectan) y, si no, se carga del paquete al abrir la pantalla.
  VitalReferenceCatalog? catalog;

  @override
  void initState() {
    super.initState();
    catalog = widget.referenceCatalog;
    if (catalog == null) {
      unawaited(_loadCatalog());
    }
  }

  Future<void> _loadCatalog() async {
    final repository =
        widget.referenceRepository ?? const AssetVitalReferenceRepository();
    try {
      final loaded = await repository.load();
      if (mounted) setState(() => catalog = loaded);
    } catch (_) {
      // Sin catálogo la pantalla sigue siendo útil: se capturan las constantes
      // y no se clasifican, que es el comportamiento seguro.
    }
  }

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  IconData speciesIcon(String raw) {
    final s = raw.toLowerCase();
    if (s.contains('equin')) return VetIcons.horse;
    if (s.contains('bovin')) return VetIcons.cow;
    if (s.contains('porcin')) return VetIcons.pig;
    if (s.contains('ave') || s.contains('avian')) return VetIcons.bird;
    if (s.contains('conej')) return VetIcons.rabbit;
    if (s.contains('rept')) return VetIcons.lizard;
    return VetIcons.paw;
  }

  String? get pam {
    try {
      return calculatedPam(
        controllers['bp_systolic']!.text,
        controllers['bp_diastolic']!.text,
      );
    } on FormatException {
      return null;
    }
  }

  Future<void> chooseObservedAt() async {
    final local = observedAt.toLocal();
    final date = await showDatePicker(
      context: context,
      initialDate: local,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(local),
    );
    if (time == null || !mounted) return;
    final next = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    if (next.isAfter(DateTime.now().add(const Duration(minutes: 1)))) {
      setState(() => error = 'La hora observada no puede estar en el futuro.');
      return;
    }
    setState(() {
      observedAt = next;
      error = null;
    });
  }

  Future<void> save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final values = <String, String?>{
        for (final key in const [
          'fc',
          'fr',
          'temperature',
          'tllc',
          'bp_systolic',
          'bp_diastolic',
        ])
          key: controllers[key]!.text,
      };
      final payload = Map<String, dynamic>.from(
        validateVitalSet(
          values: values,
          performedBy: widget.member.userId,
          observedAt: observedAt,
          mucosaColor: mucosaColor,
          mucosaHumidity: mucosaHumidity,
          notes: controllers['notes']!.text,
        ),
      );
      final snapshots = catalog?.snapshotFor(
        species: widget.caseData.patientSpecies,
        values: values,
      );
      if (snapshots != null && snapshots.isNotEmpty) {
        payload['reference_snapshot'] = snapshots;
      }
      await widget.repository.vitals(
        widget.caseData.id,
        payload,
        newOperationId(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e.message
              : 'No se guardaron las constantes. Actualiza y revisa permisos.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  List<VitalReferenceReading> referenceReadings(String key) {
    final active = catalog;
    if (active == null) return const [];
    return active.readings(
      species: widget.caseData.patientSpecies,
      parameter: key,
      rawValue: controllers[key]?.text,
    );
  }

  static String bandLabel(VitalBand band) => switch (band) {
    VitalBand.low => 'Bajo',
    VitalBand.alert => 'Alerta',
    VitalBand.normal => 'Normal',
    VitalBand.high => 'Alto',
  };

  Widget numberField(
    String key,
    String label,
    String unit, {
    String? helper,
    IconData? icon,
  }) {
    final readings = referenceReadings(key);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: controllers[key],
          enabled: !busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: label,
            suffixText: unit,
            helperText: helper,
            prefixIcon: icon == null ? null : Icon(icon),
          ),
          onChanged: (_) => setState(() {}),
        ),
        for (final reading in readings) ...[
          const SizedBox(height: 7),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (reading.band != null)
                VetStatusBadge(
                  label: bandLabel(reading.band!),
                  kind: bandKind(reading.band!),
                ),
              Text(
                'Ref: ${reading.range}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              if (!reading.verified)
                VetStatusBadge(
                  label: 'sin verificar',
                  kind: VetBadgeKind.unverified,
                ),
            ],
          ),
          // La cita va en letra muy pequeña pero legible, pegada a su valor.
          Padding(
            padding: const EdgeInsets.only(top: 2, left: 2),
            child: Text(
              reading.entry.note == null
                  ? reading.entry.source
                  : '${reading.entry.source} · ${reading.entry.note}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ],
    );
  }

  static VetBadgeKind bandKind(VitalBand band) => switch (band) {
    VitalBand.low || VitalBand.high => VetBadgeKind.warning,
    VitalBand.alert => VetBadgeKind.information,
    VitalBand.normal => VetBadgeKind.success,
  };

  BoxDecoration softDecoration(BuildContext context, {bool accent = false}) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: accent
            ? [
                theme.colorScheme.primary.withValues(alpha: dark ? 0.28 : 0.18),
                theme.colorScheme.secondary.withValues(alpha: dark ? 0.18 : 0.11),
              ]
            : dark
            ? const <Color>[VetColors.darkRaised, VetColors.darkCanvas]
            : const [Color(0xFFFFFFFF), Color(0xFFF1F6FA)],
      ),
      borderRadius: BorderRadius.circular(24),
      border: Border.all(
        color: dark
            ? VetColors.darkBorder
            : const Color(0xFFE4EDF3),
      ),
      // El par del sistema, no uno a mano. Estos valores (7/8 y 18 de
      // desenfoque) son los de antes del relieve mas suave:
      // neuShadows se bajo entonces a 3/3 y 14 y estos dos sitios se quedaron
      // con los duros, asi que la misma app tenia dos profundidades.
      boxShadow: neuShadows(dark, depth: 1.2),
    );
  }

  Widget choiceGroup(
    String title,
    Map<String, String> options,
    String? value,
    ValueChanged<String?> changed,
  ) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in options.entries)
                glowChip(ChoiceChip(
                  label: Text(option.value),
                  selected: value == option.key,
                  onSelected: busy
                      ? null
                      : (selected) => changed(selected ? option.key : null),
                )),
            ],
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final species = speciesLabel(widget.caseData.patientSpecies);
    final date = observedAt.toLocal();
    final weight = widget.latestWeight?.trim();

    Widget sectionTitle(IconData icon, String title, {String? subtitle}) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: softDecoration(context, accent: true),
          child: Icon(icon, color: theme.colorScheme.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleLarge),
              if (subtitle != null)
                Text(subtitle, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Monitor de constantes'),
        centerTitle: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 36),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: softDecoration(context, accent: true),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.colorScheme.surface.withValues(alpha: 0.72),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Icon(
                    speciesIcon(widget.caseData.patientSpecies),
                    size: 30,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.caseData.patientName,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        [
                          species,
                          if (widget.caseData.patientBreed.trim().isNotEmpty)
                            widget.caseData.patientBreed.trim(),
                          if (weight != null && weight.isNotEmpty) '$weight kg',
                        ].join(' · '),
                      ),
                    ],
                  ),
                ),
                Chip(
                  avatar: Icon(
                    speciesIcon(widget.caseData.patientSpecies),
                    size: 16,
                  ),
                  label: Text(species),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Container(
            decoration: softDecoration(context),
            child: ListTile(
              leading: Icon(
                VetIcons.clock,
                color: theme.colorScheme.primary,
              ),
              title: const Text('Hora observada'),
              subtitle: Text(
                '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} · '
                '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}',
              ),
              trailing: const Icon(VetIcons.calendarClock),
              onTap: busy ? null : chooseObservedAt,
            ),
          ),
          const SizedBox(height: 26),
          sectionTitle(
            VetIcons.heartPulse,
            'Constantes',
            subtitle: 'Registro estructurado del examen físico',
          ),
          const SizedBox(height: 16),
          numberField(
            'fc',
            'Frecuencia cardíaca',
            'lpm',
            icon: VetIcons.heart,
          ),
          const SizedBox(height: 12),
          numberField(
            'fr',
            'Frecuencia respiratoria',
            'rpm',
            icon: VetIcons.wind,
          ),
          const SizedBox(height: 12),
          numberField(
            'temperature',
            'Temperatura',
            '°C',
            icon: VetIcons.thermometer,
          ),
          const SizedBox(height: 12),
          numberField(
            'tllc',
            'Tiempo de llenado capilar',
            's',
            icon: VetIcons.stopwatch,
          ),
          const SizedBox(height: 28),
          sectionTitle(
            VetIcons.drop,
            'Presión arterial',
            subtitle: 'PAS y PAD se guardan como pareja',
          ),
          const SizedBox(height: 16),
          numberField(
            'bp_systolic',
            'PAS',
            'mmHg',
            icon: VetIcons.arrowUp,
          ),
          const SizedBox(height: 12),
          numberField(
            'bp_diastolic',
            'PAD',
            'mmHg',
            icon: VetIcons.arrowDown,
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: softDecoration(context, accent: true),
            child: Row(
              children: [
                Icon(
                  VetIcons.calculator,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PAM calculada',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text('(PAS + 2 × PAD) / 3'),
                    ],
                  ),
                ),
                Text(
                  pam == null ? '—' : '$pam mmHg',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          sectionTitle(
            VetIcons.drop,
            'Mucosas',
            subtitle: 'Color y humedad se registran por separado',
          ),
          const SizedBox(height: 16),
          choiceGroup(
            'Color de mucosas',
            vitalMucosaColors,
            mucosaColor,
            (value) => setState(() => mucosaColor = value),
          ),
          const SizedBox(height: 20),
          choiceGroup(
            'Humedad de mucosas',
            vitalMucosaHumidity,
            mucosaHumidity,
            (value) => setState(() => mucosaHumidity = value),
          ),
          const SizedBox(height: 28),
          sectionTitle(
            VetIcons.document,
            'Observaciones',
            subtitle: 'Hallazgos adicionales del examen físico',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: controllers['notes'],
            enabled: !busy,
            maxLength: 4000,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Observaciones del examen físico',
              alignLabelWithHint: true,
              prefixIcon: Icon(VetIcons.noteEdit),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: softDecoration(context),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  VetIcons.shieldCheck,
                  color: theme.colorScheme.secondary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        catalog == null
                            ? 'Interpretación automática todavía desactivada'
                            : 'Referencias clínicas de consulta activas',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        catalog == null
                            ? 'Se guardan hechos estructurados. $species aún no tiene rangos '
                                'de referencia cargados en el catálogo, por lo que '
                                'VetDosis no clasificará estos valores como normales o anormales.'
                            : 'Los indicadores comparan contra el catálogo '
                                '${catalog!.version}. Se muestran todas las fuentes con su '
                                'cita; las aún no revisadas por un MVZ van marcadas «sin '
                                'verificar» y no se anexan al expediente. Estar dentro de un '
                                'rango de referencia no equivale a un diagnóstico.',
                      ),
                      if (widget.referenceLibrary != null)
                        TextButton.icon(
                          onPressed: () => Navigator.push<void>(context, MaterialPageRoute(builder: (_) => ReferenceLibraryScreen(
                            repository: widget.referenceLibrary!,
                            clinicId: widget.member.clinicId,
                            initialSearch: species,
                          ))),
                          icon: const Icon(VetIcons.book),
                          label: const Text('Consultar referencias fisiológicas'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                error!,
                style: TextStyle(color: theme.colorScheme.onErrorContainer),
              ),
            ),
          ],
          const SizedBox(height: 18),
          SizedBox(
            height: 54,
            child: FilledButton.icon(
              onPressed: busy ? null : save,
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              icon: const Icon(VetIcons.save),
              label: Text(
                busy ? 'Guardando…' : 'Guardar constantes en historial clínico',
              ),
            ),
          ),
        ],
      ),
    );
  }

}
