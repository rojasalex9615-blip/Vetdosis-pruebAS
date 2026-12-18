import '../../../core/widgets/glass_surface.dart';
import '../domain/dose_math_seed.dart';
import '../../../core/widgets/workspace_panel.dart';
import '../../../core/widgets/neu_identity.dart';
import '../../../core/widgets/neu_header_card.dart';
import '../../../core/widgets/calculator_surface.dart';
import 'package:flutter/material.dart';
import '../domain/quantity.dart';
import '../../../vet_ui/vet_icons.dart';

enum DoseMathMode {
  concentration('Volumen desde dosis y concentración'),
  ruleOfThree('Regla de tres por peso'),
  perAnimal('Dosis fija por individuo'),
  internationalUnits('Unidades internacionales tras reconstitución'),
  conversion('Conversión métrica');

  const DoseMathMode(this.label);
  final String label;
}

/// Arithmetic helpers only. All clinical inputs are supplied by the clinician.
class DoseMathTools extends StatefulWidget {
  const DoseMathTools({
    super.key,
    this.onChoosePatient,
    this.visualReference = false,
    this.initialInputs,
    this.validateInputs,
    this.showHeading = true,
    this.patientChooserLabel = 'Elegir paciente, peso y fármaco',
    this.initialMode = DoseMathMode.concentration,
    this.showModeSelector = true,
  });

  /// Shared cushioned family; enabled by the app when neumorphic style is selected.
  final bool visualReference, showHeading;
  final String patientChooserLabel;
  final DoseMathSeed? initialInputs;
  final Future<bool> Function()? validateInputs;
  final Future<void> Function()? onChoosePatient;
  final DoseMathMode initialMode;
  final bool showModeSelector;

  @override
  State<DoseMathTools> createState() => _DoseMathToolsState();
}

class _DoseMathToolsState extends State<DoseMathTools> {
  final _controllers = <String, TextEditingController>{
    for (final key in [
      'weight',
      'dose',
      'concentration',
      'baselineVolume',
      'baselineWeight',
      'totalUnits',
      'finalVolume',
      'unitsPerKg',
      'amount',
      'dosePerAnimal',
      'animalCount',
    ])
      key: TextEditingController(),
  };
  bool reviewed = true, checking = false;
  @override
  void initState() {
    super.initState();
    mode = widget.initialMode;
    final inputs = widget.initialInputs;
    if (inputs != null) {
      _controllers['weight']!.text = inputs.weight;
      _controllers['dose']!.text = inputs.dose;
      _controllers['concentration']!.text = inputs.concentration;
    }
  }

  DoseMathMode mode = DoseMathMode.concentration;
  bool get referenceStyle => widget.visualReference;
  String fromUnit = 'kg';
  String perAnimalUnit = 'mg';
  String toUnit = 'g';
  String? result;
  String? formula;
  String? concentrationDetail;
  String? error;

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Quantity _positive(String key, String label) {
    final value = Quantity.parse(_controllers[key]!.text);
    if (!value.positive) {
      throw FormatException('$label debe ser mayor que cero.');
    }
    return value;
  }

  Future<void> calculate() async {
    if (checking) return;
    if (widget.initialInputs != null && !reviewed) {
      setState(() => error = 'Confirma los datos actuales antes de calcular.');
      return;
    }
    if (widget.validateInputs != null) {
      setState(() => checking = true);
      var valid = false;
      try {
        valid = await widget.validateInputs!();
      } catch (_) {
        valid = false;
      }
      if (!mounted) return;
      setState(() => checking = false);
      if (!valid) {
        setState(() {
          result = null;
          formula = null;
          concentrationDetail = null;
          _controllers['weight']!.clear();
          reviewed = false;
          error =
              'El peso o los permisos ya no están vigentes. Vuelve a seleccionar al paciente.';
        });
        return;
      }
    }
    if (widget.initialInputs != null && !reviewed) {
      setState(
        () => error =
            'Los datos cambiaron. Confirma los valores actuales antes de calcular.',
      );
      return;
    }
    performCalculation();
  }

  void performCalculation() {
    setState(() {
      result = null;
      formula = null;
      concentrationDetail = null;
      error = null;
    });
    try {
      late Quantity value;
      late String answer;
      late String equation;
      switch (mode) {
        case DoseMathMode.concentration:
          final weight = _positive('weight', 'Peso');
          final dose = _positive('dose', 'Dosis indicada');
          final concentration = _positive('concentration', 'Concentración');
          value = weight * dose / concentration;
          answer = '${value.display()} mL';
          equation =
              '${weight.display()} kg × ${dose.display()} mg/kg ÷ ${concentration.display()} mg/mL';
        case DoseMathMode.perAnimal:
          final each = _positive('dosePerAnimal', 'Cantidad por individuo');
          final animals = _positive('animalCount', 'Número de individuos');
          if (animals.n % animals.d != BigInt.zero) {
            throw const FormatException(
              'El número de individuos debe ser entero.',
            );
          }
          value = each * animals;
          answer = '${value.display()} $perAnimalUnit';
          equation =
              '${each.display()} $perAnimalUnit por individuo × ${animals.display()} individuos. El peso no interviene.';
        case DoseMathMode.ruleOfThree:
          final targetWeight = _positive('weight', 'Peso del paciente');
          final baselineWeight = _positive(
            'baselineWeight',
            'Peso de referencia',
          );
          final baselineVolume = _positive(
            'baselineVolume',
            'Volumen de referencia',
          );
          value = baselineVolume * targetWeight / baselineWeight;
          answer = '${value.display()} mL';
          equation =
              '${baselineVolume.display()} mL ÷ ${baselineWeight.display()} kg × ${targetWeight.display()} kg';
        case DoseMathMode.internationalUnits:
          final weight = _positive('weight', 'Peso');
          final dose = _positive('unitsPerKg', 'Dosis indicada');
          final totalUnits = _positive('totalUnits', 'UI totales del frasco');
          final finalVolume = _positive(
            'finalVolume',
            'Volumen final reconstituido',
          );
          final concentration = totalUnits / finalVolume;
          value = weight * dose / concentration;
          answer = '${value.display()} mL';
          equation =
              '${weight.display()} kg × ${dose.display()} UI/kg ÷ (${totalUnits.display()} UI ÷ ${finalVolume.display()} mL)';
          concentrationDetail =
              'Concentración reconstituida: ${concentration.display()} UI/mL';
        case DoseMathMode.conversion:
          final amount = _positive('amount', 'Cantidad');
          final from = _unitFactor(fromUnit);
          final to = _unitFactor(toUnit);
          if (from.dimension != to.dimension) {
            throw const FormatException(
              'Elige unidades de la misma dimensión.',
            );
          }
          value = amount * from.factor / to.factor;
          answer = '${value.display()} $toUnit';
          equation = '${amount.display()} $fromUnit → $toUnit';
      }
      setState(() {
        result = answer;
        formula = equation;
      });
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  ({Quantity factor, String dimension}) _unitFactor(String unit) =>
      switch (unit) {
        'kg' => (factor: Quantity.parse('1000000'), dimension: 'masa'),
        'g' => (factor: Quantity.parse('1000'), dimension: 'masa'),
        'mg' => (factor: Quantity.parse('1'), dimension: 'masa'),
        'L' => (factor: Quantity.parse('1000'), dimension: 'volumen'),
        'mL' || 'cc' => (factor: Quantity.parse('1'), dimension: 'volumen'),
        _ => throw const FormatException('Unidad no disponible.'),
      };

  Widget _field(String key, String label) {
    void change(String _) => setState(() {
      if (widget.initialInputs != null) reviewed = false;
      result = null;
      formula = null;
      concentrationDetail = null;
      error = null;
    });
    if (!referenceStyle) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          key: ValueKey(key),
          controller: _controllers[key],
          readOnly:
              key == 'weight' && widget.initialInputs?.recordedWeight == true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: label,
            helperText: calculatorUnitHint(label),
            helperMaxLines: 3,
            border: const OutlineInputBorder(),
          ),
          onChanged: change,
        ),
      );
    }
    final unit = RegExp(r'\(([^)]+)\)').firstMatch(label)?.group(1);
    return Builder(
      builder: (context) => Padding(
        padding: const EdgeInsets.only(bottom: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
              child: Text(
                label.replaceFirst(RegExp(r'\s*\([^)]+\)'), ''),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Semantics(
              label: label,
              child: TextField(
                key: ValueKey(key),
                controller: _controllers[key],
                readOnly:
                    key == 'weight' &&
                    widget.initialInputs?.recordedWeight == true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: Theme.of(context).textTheme.titleMedium,
                decoration: InputDecoration(
                  hintText: '0,00',
                  suffixText: unit,
                  suffixStyle: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(fontSize: 12),
                ),
                onChanged: change,
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _inputs() => switch (mode) {
    DoseMathMode.concentration => [
      _field('weight', 'Peso (kg)'),
      _field('dose', 'Dosis indicada por el MVZ (mg/kg)'),
      _field('concentration', 'Concentración (mg/mL)'),
    ],
    DoseMathMode.perAnimal => [
      const Text(
        'Por animal, gato o individuo: la cantidad es fija y no se multiplica por kg. Captura únicamente la modalidad por individuo indicada en la fuente.',
      ),
      _field('dosePerAnimal', 'Cantidad indicada por individuo'),
      DropdownButtonFormField<String>(
        borderRadius: neuDropdownRadius(context),
        initialValue: perAnimalUnit,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Unidad de la cantidad por individuo',
        ),
        items: [
          for (final unit in [
            'mg',
            'mL',
            'tableta',
            'comprimido',
            'cápsula',
            'sobre',
            'bolo',
          ])
            DropdownMenuItem(value: unit, child: Text(unit)),
        ],
        onChanged: (unit) => setState(() {
          perAnimalUnit = unit ?? perAnimalUnit;
          if (widget.initialInputs != null) reviewed = false;
          result = null;
          formula = null;
          error = null;
        }),
      ),
      _field('animalCount', 'Número de individuos'),
    ],
    DoseMathMode.ruleOfThree => [
      _field('baselineVolume', 'Volumen indicado de referencia (mL)'),
      _field('baselineWeight', 'Peso de referencia (kg)'),
      _field('weight', 'Peso del paciente (kg)'),
    ],
    DoseMathMode.internationalUnits => [
      _field('totalUnits', 'UI totales declaradas en el frasco'),
      _field('finalVolume', 'Volumen final tras reconstituir (mL)'),
      _field('weight', 'Peso del paciente (kg)'),
      _field('unitsPerKg', 'Dosis indicada por el MVZ (UI/kg)'),
    ],
    DoseMathMode.conversion => [
      _field('amount', 'Cantidad'),
      Row(
        children: [
          Expanded(
            child: _unitPicker(
              fromUnit,
              (value) => setState(() => fromUnit = value),
            ),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Icon(VetIcons.arrowForward),
          ),
          Expanded(
            child: _unitPicker(
              toUnit,
              (value) => setState(() => toUnit = value),
            ),
          ),
        ],
      ),
    ],
  };

  Widget _unitPicker(String value, ValueChanged<String> changed) =>
      DropdownButtonFormField<String>(
        borderRadius: neuDropdownRadius(context),
        initialValue: value,
        isExpanded: true,
        decoration: const InputDecoration(
          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 18),
          border: OutlineInputBorder(),
        ),
        items: const ['kg', 'g', 'mg', 'L', 'mL', 'cc']
            .map((unit) => DropdownMenuItem(value: unit, child: Text(unit)))
            .toList(),
        onChanged: (next) {
          if (next != null) {
            changed(next);
            setState(() {
              if (widget.initialInputs != null) reviewed = false;
              result = null;
              formula = null;
              concentrationDetail = null;
            });
          }
        },
      );

  @override
  Widget build(BuildContext context) => CalculatorSurface(
    id: mode.name,
    referenceStyle: referenceStyle,
    child: referenceStyle ? Builder(builder: form) : form(context),
  );

  Widget resultPanel(Widget child) => referenceStyle
      ? WorkspacePanel(radius: 32, depth: 1.3, softLighting: true, child: child)
      : Card(child: child);

  Widget form(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.showHeading)
        CalculatorHeading(id: mode.name, title: 'Operaciones de dosis'),
      if (widget.initialInputs case final inputs?) ...[
        const SizedBox(height: 8),
        if (inputs.patientName != null) Text('Paciente: ${inputs.patientName}'),
        Text(
          inputs.recordedWeight
              ? 'Peso registrado revisado; se comprueba su vigencia antes de calcular.'
              : 'Datos revisados desde la etiqueta. Puedes corregirlos antes de calcular.',
        ),
      ],
      const SizedBox(height: 8),
      const Text(
        'Operaciones matemáticas. Ingresa únicamente parámetros ya indicados y confirma las unidades y la presentación con el MVZ.',
      ),
      const SizedBox(height: 16),
      if (widget.showModeSelector)
        CalculatorSelectorCard(
          id: mode.name,
          title: 'Tipo de cálculo',
          referenceStyle: referenceStyle,
          child: DropdownButtonFormField<DoseMathMode>(
            borderRadius: neuDropdownRadius(context),
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontSize: 14),
            isDense: false,
            itemHeight: referenceStyle ? null : kMinInteractiveDimension,
            isExpanded: true,
            initialValue: mode,
            decoration: InputDecoration(
              helperText: mode.label,
              helperMaxLines: 3,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
              enabledBorder: referenceStyle
                  ? NeuInputBorder(
                      depth: 1.8,
                      dark: Theme.of(context).brightness == Brightness.dark,
                    )
                  : const OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                      borderSide: BorderSide(color: Color(0xFFBCCBD3)),
                    ),
              border: const OutlineInputBorder(),
            ),
            items: DoseMathMode.values
                .map(
                  (item) => DropdownMenuItem(
                    value: item,
                    child: Text(
                      item.label,
                      maxLines: referenceStyle ? null : 1,
                      softWrap: true,
                      overflow: referenceStyle
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) => setState(() {
              mode = value ?? mode;
              if (widget.initialInputs != null) reviewed = false;
              result = null;
              formula = null;
              concentrationDetail = null;
              error = null;
            }),
          ),
        ),
      const SizedBox(height: 16),
      if (widget.onChoosePatient != null &&
          mode == DoseMathMode.concentration) ...[
        if (referenceStyle)
          NeuPrimaryButton(
            soft: true,
            dense: true,
            color: calculatorActionColor(context, mode.name),
            onPressed: widget.onChoosePatient,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(VetIcons.userSearch, size: 20),
                SizedBox(width: 10),
                Flexible(
                  child: Text(
                    widget.patientChooserLabel,
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          )
        else
          OutlinedButton.icon(
            onPressed: widget.onChoosePatient,
            icon: const Icon(VetIcons.userSearch),
            label: Text(widget.patientChooserLabel),
          ),
        if (referenceStyle) const SizedBox(height: 16),
      ],
      if (referenceStyle)
        NeuHeaderCard(
          title: 'Datos del cálculo',
          icon: VetIcons.sliders,
          color: calculatorIdentity(mode.name).color,
          soft: true,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(children: _inputs()),
          ),
        ),
      if (!referenceStyle) ..._inputs(),
      if (widget.initialInputs != null)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: reviewed,
          title: const Text(
            'Confirmo que los valores y unidades actuales son correctos',
          ),
          onChanged: checking
              ? null
              : (v) => setState(() {
                  reviewed = v == true;
                  result = null;
                  formula = null;
                  concentrationDetail = null;
                }),
        ),
      if (checking) const LinearProgressIndicator(),
      if (referenceStyle) const SizedBox(height: 22),
      if (referenceStyle)
        NeuPrimaryButton(
          soft: true,
          dense: true,
          color: calculatorActionColor(context, mode.name),
          onPressed: checking ? null : calculate,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(VetIcons.calculator, size: 21),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  mode == DoseMathMode.conversion
                      ? 'Convertir unidades'
                      : 'Calcular volumen',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        )
      else
        FilledButton.icon(
          onPressed: checking ? null : calculate,
          icon: const Icon(VetIcons.calculator),
          label: const Text('Calcular'),
        ),
      if (error case final message?)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            message,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      if (result case final value?) ...[
        const SizedBox(height: 16),
        resultPanel(
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Resultado matemático'),
                const SizedBox(height: 4),
                Text(value, style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 4),
                Text(formula ?? ''),
                if (concentrationDetail != null) Text(concentrationDetail!),
              ],
            ),
          ),
        ),
      ],
    ],
  );
}
