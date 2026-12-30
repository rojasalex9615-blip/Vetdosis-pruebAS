import 'package:flutter/material.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_theme.dart';
import '../../../vet_ui/vet_neu_choice_strip.dart';
import '../domain/anesthesia_record.dart';
import '../domain/geriatric_anesthesia_catalog.dart';
import 'geriatric_anesthesia_review.dart';

/// Local working draft. No automatic drug recommendations or clinical targets.
class AnesthesiaScreen extends StatefulWidget {
  const AnesthesiaScreen({super.key, this.openTool, this.saveRecord,
    this.patientName, this.species, this.weight, this.initialRecord,
    this.geriatricCatalog, this.readOnly = false});
  final bool readOnly;

  final AnesthesiaRecord? initialRecord;
  final GeriatricAnesthesiaCatalog? geriatricCatalog;

  final Future<void> Function(AnesthesiaRecord record)? saveRecord;
  final String? patientName, species, weight;

  final void Function(BuildContext, String, String)? openTool;

  @override
  State<AnesthesiaScreen> createState() => _AnesthesiaScreenState();
}

class _AnesthesiaScreenState extends State<AnesthesiaScreen> {
  static const supportTools = <String, List<(String, String)>>{
    'Evaluación preanestésica': [
      ('fisiologia', 'Referencias fisiológicas'),
      ('laboratorio', 'Referencias de laboratorio'),
    ],
    'Plan anestésico y analgesia': [
      ('dose', 'Dosis y volumen'),
      ('cri', 'Infusión continua (CRI)'),
      ('fluids', 'Fluidoterapia'),
    ],
    'Monitorización': [
      ('fisiologia', 'Referencias fisiológicas'),
      ('laboratorio', 'Referencias de laboratorio'),
    ],
  };
  static const identityFields = ['Paciente / identificación', 'Especie'];
  static const sections = <String, List<String>>{
    'Evaluación preanestésica': [
      ...identityFields, 'Peso (kg)',
      'Antecedentes y exploración', 'Ayuno', 'Clasificación ASA (criterio MVZ)',
      'Fragilidad (escala y resultado registrado por MVZ)',
      'Comorbilidades y función basal',
    ],
    'Plan anestésico y analgesia': [
      'Procedimiento', 'Premedicación', 'Inducción', 'Mantenimiento',
      'Analgesia', 'Reversión y contingencias',
      'Plan por etapas — preanestesia',
      'Plan por etapas — transanestesia',
      'Plan por etapas — recuperación',
      'Criterios de reevaluación y contingencias acordados',
    ],
    'Equipamiento y vía aérea': [
      'Circuito anestésico', 'Comprobación de fugas', 'Fuente de oxígeno',
      'Tubo endotraqueal / dispositivo', 'Modo ventilatorio',
      'Volumen corriente (mL)', 'PEEP (cmH₂O)', 'Relación I:E',
      'Presión inspiratoria (cmH₂O)', 'Observaciones de equipo',
    ],
    'Monitorización': [
      'Frecuencia cardiaca', 'Frecuencia respiratoria', 'SpO₂ (%)',
      'EtCO₂ (mmHg)', 'Presión arterial (mmHg)',
      'Presión sistólica (mmHg)', 'Presión diastólica (mmHg)',
      'Presión media (mmHg)', 'Temperatura (°C)',
      'Observaciones y hora de medición',
    ],
    'Complicaciones': [
      'Incidencia y hora', 'Hallazgos clínicos', 'Intervenciones realizadas',
      'Respuesta y reevaluación',
    ],
    'Recuperación': [
      'Hora de fin', 'Estado de consciencia', 'Ventilación y oxigenación',
      'Dolor y analgesia', 'Incidencias', 'Criterios de alta del MVZ',
    ],
    'Revisión geriátrica (solo referencia)': [],
  };
  static const fieldGuidance = <String, String>{
    'Clasificación ASA (criterio MVZ)':
        'Captura la clase y el criterio del MVZ; no se calcula automáticamente.',
    'Fragilidad (escala y resultado registrado por MVZ)':
        'Registra la escala usada y el resultado clínico. No se asigna una puntuación automática.',
    'Comorbilidades y función basal':
        'Incluye enfermedades concurrentes, tratamiento y función basal relevante.',
    'Plan por etapas — preanestesia':
        'Evaluación, preparación, optimización y criterios de proceder o posponer.',
    'Plan por etapas — transanestesia':
        'Objetivos, responsables, monitorización y contingencias según criterio clínico.',
    'Plan por etapas — recuperación':
        'Vigilancia, analgesia, criterios de reevaluación y alta definidos por el MVZ.',
    'Criterios de reevaluación y contingencias acordados':
        'Documenta cuándo reevaluar y qué hacer; no se generan recomendaciones automáticas.',
  };
  final controllers = <String, TextEditingController>{};
  int selected = 0;
  bool saving = false;
  AnesthesiaRecord snapshot() => AnesthesiaRecord(
    fields: {for (final entry in controllers.entries) entry.key: entry.value.text},
    readings: readings,
  );
  Future<void> save() async {
    if (widget.readOnly || saving || widget.saveRecord == null) return;
    setState(() => saving = true);
    try {
      recordReading();
      await widget.saveRecord!(snapshot());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar. Conserva el registro y reintenta.')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }
  String chartField = 'Frecuencia cardiaca';
  final readings = <(DateTime, Map<String, String>)>[];

  DateTime? measuredAt;

  Future<void> chooseMeasurementTime() async {
    final now = DateTime.now();
    final day = await showDatePicker(context: context, initialDate: measuredAt ?? now,
      firstDate: DateTime(2000), lastDate: now);
    if (day == null || !mounted) return;
    final time = await showTimePicker(context: context,
      initialTime: TimeOfDay.fromDateTime(measuredAt ?? now));
    if (time == null || !mounted) return;
    final instant = DateTime(day.year, day.month, day.day, time.hour, time.minute);
    if (instant.isAfter(DateTime.now())) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('La medición no puede estar en el futuro.')));
      return;
    }
    setState(() => measuredAt = instant);
  }

  void recordReading() {
    final values = <String, String>{
      for (final field in sections['Monitorización']!)
        if (controllers[field]!.text.trim().isNotEmpty)
          field: controllers[field]!.text.trim(),
    };
    if (values.isEmpty) return;
    setState(() {
      final recordedAt = DateTime.now();
      values['Hora de captura (UTC)'] = recordedAt.toUtc().toIso8601String();
      readings.add((measuredAt ?? recordedAt, values));
      readings.sort((a, b) => a.$1.compareTo(b.$1));
      measuredAt = null;
      for (final field in sections['Monitorización']!) {
        controllers[field]!.clear();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    for (final fields in sections.values) {
      for (final field in fields) {
        controllers[field] = TextEditingController();
      }
    }
    controllers['Paciente / identificación']!.text = widget.patientName ?? '';
    controllers['Especie']!.text = widget.species ?? '';
    controllers['Peso (kg)']!.text = widget.weight ?? '';
    final initial = widget.initialRecord;
    if (initial != null) {
      for (final entry in initial.fields.entries) {
        controllers[entry.key]?.text = entry.value;
      }
      readings.addAll(initial.readings);
    }
  }

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  (IconData, Color) _sectionStyle(String name) => switch (name) {
    'Evaluación preanestésica' => (VetIcons.stethoscope, VetColors.mint),
    'Plan anestésico y analgesia' => (VetIcons.syringe, VetColors.lilac),
    'Equipamiento y vía aérea' => (VetIcons.settings, VetColors.brandSky),
    'Monitorización' => (VetIcons.heartPulse, VetColors.pink),
    'Complicaciones' => (VetIcons.alertTriangle, VetColors.warning),
    'Recuperación' => (VetIcons.heartPaw, VetColors.turquoise),
    _ => (VetIcons.book, VetColors.violet),
  };

  Widget _sectionField(String title, String field) {
    final controller = controllers[field]!;
    final readOnly = widget.readOnly || saving ||
        widget.patientName != null &&
        identityFields.contains(field);
    final asa = field == 'Clasificación ASA (criterio MVZ)';
    final asaValue = controller.text.trim();
    // Free-form criteria belong to the clinician. Quick class chips must not erase them.
    final simpleAsa = const {'', 'I', 'II', 'III', 'IV', 'V'}.contains(asaValue);
    final (icon, accent) = switch (field) {
      'Paciente / identificación' => (VetIcons.idCardPaw, VetColors.brandSky),
      'Especie' => (VetIcons.paw, VetColors.mint),
      'Peso (kg)' => (VetIcons.scale, VetColors.brandSky),
      'Clasificación ASA (criterio MVZ)' => (VetIcons.clipboardChecks, VetColors.violet),
      'Premedicación' => (VetIcons.medicineBottle, VetColors.brandSky),
      'Inducción' => (VetIcons.syringe, VetColors.violet),
      'Mantenimiento' => (VetIcons.clock, VetColors.mint),
      'Analgesia' => (VetIcons.heartPulse, VetColors.lavender),
      'Reversión y contingencias' => (VetIcons.alertTriangle, VetColors.warning),
      _ => (VetIcons.clipboardList, VetColors.brandSky),
    };
    final identity = identityFields.contains(field);
    final input = TextField(
      key: ValueKey(field),
      controller: controller,
      readOnly: readOnly,
      onChanged: asa ? (_) => setState(() {}) : null,
      decoration: InputDecoration(
        labelText: field,
        prefixIcon: identity
            ? VetBareIcon(icon: icon, accent: accent, size: 21, glow: true)
            : null,
        helperText: fieldGuidance[field],
        helperMaxLines: 5,
        border: const OutlineInputBorder(),
      ),
      minLines: identity ? 1 : 2,
      maxLines: 2,
    );
    if (asa || title == 'Plan anestésico y analgesia' ||
        field == 'Peso (kg)') {
      return VetCard(
        accent: accent,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(alignment: Alignment.centerLeft,
              child: VetIconBox(icon: icon, accent: accent, size: 32)),
            const SizedBox(height: 8),
            if (asa && !readOnly && simpleAsa)
              VetNeuChoiceStrip<String>(
                options: const [
                  ('I', 'ASA I', VetIcons.clipboardChecks, VetColors.mint),
                  ('II', 'ASA II', VetIcons.clipboardChecks, VetColors.brandSky),
                  ('III', 'ASA III', VetIcons.clipboardChecks, VetColors.violet),
                  ('IV', 'ASA IV', VetIcons.clipboardChecks, VetColors.pink),
                  ('V', 'ASA V', VetIcons.clipboardChecks, VetColors.warning),
                ],
                selected: asaValue,
                onChanged: (value) => setState(() => controller.text = value),
              ),
            if (asa && !readOnly && !simpleAsa)
              const Text('El campo contiene un criterio libre; edítalo manualmente para conservarlo.'),
            input,
          ],
        ),
      );
    }
    return input;
  }

  @override
  Widget build(BuildContext context) {
    final title = sections.keys.elementAt(selected);
    return Scaffold(
      appBar: AppBar(title: const Text('Anestesia y analgesia')),
      body: ListView(
        key: const ValueKey('anesthesia-screen-list'),
        padding: const EdgeInsets.all(16),
        children: [
          Text(widget.readOnly ? 'Consulta de registro histórico.' : widget.saveRecord == null
              ? 'Borrador local: los datos no se guardan al salir.'
              : 'Registro vinculado al expediente. Guarda antes de salir.'),
          if (!widget.readOnly && widget.saveRecord != null)
            FilledButton(onPressed: saving ? null : save,
              child: const Text('Guardar en expediente')),
          const SizedBox(height: 16),
          VetNeuChoiceStrip<int>(
            key: const ValueKey('anesthesia-sections'),
            selected: selected,
            revealSelection: true,
            options: [
              for (final (index, name) in sections.keys.indexed)
                (index, name, selected == index ? VetIcons.check : _sectionStyle(name).$1,
                 _sectionStyle(name).$2),
            ],
            onChanged: (index) => setState(() => selected = index),
          ),
          if (widget.openTool != null && (supportTools[title]?.isNotEmpty ?? false))
            Wrap(
              spacing: 8,
              children: [
                for (final (id, label) in supportTools[title]!)
                  OutlinedButton.icon(
                    onPressed: () => widget.openTool!(context, id,
                        controllers['Especie']!.text.trim()),
                    icon: Icon(switch (id) {
                      'dose' => VetIcons.calculator,
                      'cri' => VetIcons.syringe,
                      'fluids' => VetIcons.drop,
                      _ => VetIcons.book,
                    }),
                    label: Text(label),
                  ),
              ],
            ),
          if (title == 'Revisión geriátrica (solo referencia)')
            GeriatricAnesthesiaReview(catalog: widget.geriatricCatalog)
          else ...[
            if (title == 'Evaluación preanestésica')
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: VetCard(
                  key: const ValueKey('anesthesia-identity'),
                  child: Column(
                    spacing: 16,
                    children: [
                      for (final field in identityFields) _sectionField(title, field),
                    ],
                  ),
                ),
              ),
            for (final field in sections[title]!.where((f) => !identityFields.contains(f)))
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _sectionField(title, field),
              ),
          ],
          if (title == 'Monitorización') ...[
            DropdownButton<String>(value: chartField, isExpanded: true,
              items: [for (final field in sections['Monitorización']!.where((field) => field != 'Observaciones y hora de medición'))
                DropdownMenuItem(value: field, child: Text(field))],
              onChanged: (value) { if (value != null) setState(() => chartField = value); }),
            AnesthesiaTrend(field: chartField, readings: readings),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: widget.readOnly || saving ? null : chooseMeasurementTime,
              child: Text(measuredAt == null ? 'Hora de medición: ahora (cambiar)' : 'Hora de medición: ${measuredAt!.toLocal().toString().split('.').first}')),
            FilledButton(onPressed: widget.readOnly || saving ? null : recordReading,
              child: const Text('Registrar medición')),
            for (final (time, values) in readings.reversed)
              Card(child: ListTile(
                title: Text(time.toLocal().toString().split('.').first),
                subtitle: Text(values.entries.map((e) => '${e.key}: ${e.value}').join('\n')),
              )),
          ],
        ],
      ),
    );
  }
}

class AnesthesiaTrend extends StatelessWidget {
  const AnesthesiaTrend({super.key, required this.field, required this.readings});
  final String field;
  final List<(DateTime, Map<String, String>)> readings;
  @override
  Widget build(BuildContext context) {
    final points = <(DateTime, double)>[];
    for (final (time, values) in readings) {
      final value = double.tryParse((values[field] ?? '').trim().replaceAll(',', '.'));
      if (value != null && value.isFinite) points.add((time, value));
    }
    points.sort((a,b) => a.$1.compareTo(b.$1));
    if (points.isEmpty) return const Text('Sin mediciones numéricas para esta variable.');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Última medición: ${points.last.$2}'),
      Text('Mínimo: ${points.map((p) => p.$2).reduce((a,b) => a < b ? a : b)} · Máximo: ${points.map((p) => p.$2).reduce((a,b) => a > b ? a : b)}'),
      const Text('Tendencia observada; sin clasificación clínica automática.'),
      SizedBox(height: 180, width: double.infinity, child: CustomPaint(
        painter: _TrendPainter(points, Theme.of(context).colorScheme.primary))),
      Text('${points.first.$1.toLocal().toString().split('.').first} — ${points.last.$1.toLocal().toString().split('.').first}'),
    ]);
  }
}
class _TrendPainter extends CustomPainter {
  _TrendPainter(this.points, this.color);
  final List<(DateTime, double)> points;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 24 || size.height <= 24) return;
    var low = points.first.$2;
    var high = low;
    for (final p in points) {
      if (p.$2 < low) low = p.$2;
      if (p.$2 > high) high = p.$2;
    }
    final duration = points.last.$1.difference(points.first.$1).inMilliseconds;
    final paint = Paint()..color = color..strokeWidth = 2;
    final axis = Paint()..color = color.withAlpha(90)..strokeWidth = 1;
    canvas.drawLine(const Offset(12,12), Offset(12,size.height-12), axis);
    canvas.drawLine(Offset(12,size.height-12), Offset(size.width-12,size.height-12), axis);
    Offset? previous;
    for (final p in points) {
      final x = duration == 0 ? .5 : p.$1.difference(points.first.$1).inMilliseconds / duration;
      final y = high == low ? .5 : (p.$2-low)/(high-low);
      final point = Offset(12+x*(size.width-24), 12+(1-y)*(size.height-24));
      if (previous != null) canvas.drawLine(previous, point, paint);
      canvas.drawCircle(point, 3, paint);
      previous = point;
    }
  }
  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) => true;
}
