import '../../../core/telemetry/product_usage_consent_panel.dart';
import '../../../core/telemetry/product_usage_service.dart';
import '../../../core/widgets/glass_surface.dart';
import '../../../core/widgets/species_icons.dart';
import '../../../core/widgets/calculator_surface.dart';
import 'package:flutter/foundation.dart';
import '../../patients/domain/recorded_weight.dart';
import '../domain/manufacturer_catalog.dart';
import 'manufacturer_catalog_screen.dart';
import 'package:flutter/material.dart';

import '../domain/commercial_package_dose.dart';
import '../domain/manufacturer_pauta.dart';
import '../domain/pauta_review_gate.dart';
import '../domain/quantity.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';

/// Aviso fijo mientras la pauta del fabricante no tenga validación clínica del
/// MVZ. El build de profesores puede calcular con ella, pero el resultado nunca
/// debe confundirse con uno aprobado.
const String unvalidatedPautaNotice = 'Dato en revisión, no usar en pacientes';

/// Separate from generic pharmacological dosing.
/// Until product labels have been verified and published as reviewed data,
/// the professional transcribes the actual package instruction manually.
/// When [initialPauta] is a proportional-to-weight rule without integrity
/// warnings, its literal wording and reference are preloaded; the professional
/// still confirms before calculating.
class CommercialPackageDoseScreen extends StatefulWidget {
  const CommercialPackageDoseScreen({
    super.key,
    this.initialProduct,
    this.initialPauta,
    this.recordedWeight,
    this.validateRecordedWeight,
    this.canal = const String.fromEnvironment('APP_CHANNEL'),
  });
  final RecordedPatientWeight? recordedWeight;
  final Future<bool> Function(RecordedPatientWeight)? validateRecordedWeight;
  final ManufacturerProduct? initialProduct;
  final ManufacturerPauta? initialPauta;

  /// Canal de distribución. Se inyecta para conservar la compuerta efectiva
  /// (integración no precarga pautas sin revisar) sin depender de la compilación.
  final String canal;

  @override
  State<CommercialPackageDoseScreen> createState() =>
      _CommercialPackageDoseScreenState();
}

class _CommercialPackageDoseScreenState
    extends State<CommercialPackageDoseScreen> {
  final product = TextEditingController();
  final activeIngredient = TextEditingController();
  final presentation = TextEditingController();
  final labelWording = TextEditingController();
  final species = TextEditingController();
  final route = TextEditingController();
  final frequency = TextEditingController();
  final animalWeight = TextEditingController();
  final labelAmount = TextEditingController();
  final perKg = TextEditingController();

  ManufacturerProduct? selectedProduct;
  ManufacturerPauta? preloadedPauta;
  bool preloadedUnitMissing = false;
  @override
  void initState() {
    super.initState();
    if (widget.initialProduct != null) selectProduct(widget.initialProduct);
    final pauta = widget.initialPauta;
    if (pauta != null &&
        pauta.canCalculate &&
        pauta.calculator == PautaCalculator.package &&
        mostrarPautasSinRevisar(widget.canal)) {
      preloadedPauta = pauta;
      labelWording.text = pauta.literal;
      presentation.text = pauta.presentation;
      species.text = pauta.species;
      route.text = pauta.route;
      frequency.text = pauta.interval;
      // Identidad desde la variante exacta de la ficha, no de la primera del
      // grupo.
      if (product.text.trim().isEmpty && pauta.productName.trim().isNotEmpty) {
        product.text = pauta.productName;
      }
      if (activeIngredient.text.trim().isEmpty &&
          pauta.ingredients.trim().isNotEmpty) {
        activeIngredient.text = pauta.ingredients;
      }
      final ref = pauta.weightReference;
      final preloadedUnit = commercialPackageUnitFrom(pauta.doseUnit);
      if (preloadedUnit != null && ref != null) {
        unit = preloadedUnit;
        perKg.text = ref.kg;
        labelAmount.text = ref.amount;
      } else {
        // Sin unidad de empaque reconocida no se precarga una cantidad
        // ambigua ni se asume mL: se pide selección explícita.
        preloadedUnitMissing = true;
      }
      proportionalConfirmed = false;
    }
  }

  void selectProduct(ManufacturerProduct? value) {
    generation++;
    checkingWeight = false;
    weightApplied = false;
    selectedProduct = value;
    for (final c in [
      product,
      activeIngredient,
      presentation,
      labelWording,
      species,
      route,
      frequency,
      animalWeight,
      labelAmount,
      perKg,
    ]) {
      c.clear();
    }
    product.text = value?.name ?? '';
    proportionalConfirmed = false;
    preloadedPauta = null;
    preloadedUnitMissing = false;
    tabletSplitAllowedByLabel = false;
    tabletParts = 2;
    unit = null;
    result = null;
    error = null;
  }

  Future<void> chooseProduct() async {
    final next = await Navigator.push<ManufacturerProduct>(
      context,
      MaterialPageRoute(
        builder: (_) => const ManufacturerCatalogScreen(selectOnly: true),
      ),
    );
    if (!mounted || next == null) return;
    setState(() => selectProduct(next));
  }

  CommercialPackageUnit? unit;
  bool proportionalConfirmed = false;
  bool tabletSplitAllowedByLabel = false;
  int tabletParts = 2;
  CommercialPackageResult? result;
  String? error;
  bool checkingWeight = false, weightApplied = false;
  int generation = 0;
  List<Object> get inputSnapshot => [
    product.text,
    activeIngredient.text,
    presentation.text,
    labelWording.text,
    species.text,
    route.text,
    frequency.text,
    animalWeight.text,
    labelAmount.text,
    perKg.text,
    unit?.name ?? "",
    proportionalConfirmed,
    tabletSplitAllowedByLabel,
    tabletParts,
  ];
  @override
  void didUpdateWidget(covariant CommercialPackageDoseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.recordedWeight, next = widget.recordedWeight;
    if ((previous == null) != (next == null) ||
        (previous != null && next != null && !previous.sameMeasurement(next)) ||
        oldWidget.validateRecordedWeight != widget.validateRecordedWeight) {
      generation++;
      checkingWeight = false;
      weightApplied = false;
      animalWeight.clear();
      result = null;
      error = null;
    }
  }

  Future<bool> useRecordedWeight() async {
    final source = widget.recordedWeight;
    if (source == null || checkingWeight) return false;
    final revision = generation;
    setState(() {
      checkingWeight = true;
      result = null;
      error = null;
    });
    var valid = false;
    try {
      valid = await widget.validateRecordedWeight?.call(source) ?? false;
    } catch (_) {
      valid = false;
    }
    if (!mounted || generation != revision) return false;
    valid = valid && widget.recordedWeight?.sameMeasurement(source) == true;
    setState(() {
      checkingWeight = false;
      weightApplied = valid;
      animalWeight.text = valid ? source.kg : '';
      if (!valid) {
        error =
            'El peso registrado ya no se pudo comprobar. Revisa el paciente y la medición antes de continuar.';
      }
    });
    return valid;
  }

  @override
  void dispose() {
    generation++;
    for (final c in [
      product,
      activeIngredient,
      presentation,
      labelWording,
      species,
      route,
      frequency,
      animalWeight,
      labelAmount,
      perKg,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void invalidate(TextEditingController controller) {
    final labelChanged = controller != animalWeight;
    if (!labelChanged && result == null && error == null) return;
    setState(() {
      if (labelChanged) resetConfirmation();
      result = null;
      error = null;
    });
  }

  void resetConfirmation() {
    proportionalConfirmed = false;
    tabletSplitAllowedByLabel = false;
    tabletParts = 2;
  }

  Quantity positive(TextEditingController controller, String label) {
    try {
      final number = Quantity.parse(controller.text);
      if (number.positive) return number;
    } on FormatException {
      // Identifica el campo que necesita corrección.
    }
    throw FormatException(
      'Revisa $label. Escribe un número mayor que cero sin separadores de miles.',
    );
  }

  final _feedback = GlobalKey();

  Future<void> calculate() async {
    FocusScope.of(context).unfocus();
    await _calculate();
    if (!mounted || (result == null && error == null)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _feedback.currentContext;
      if (target != null) {
        Scrollable.ensureVisible(
          target,
          alignment: .2,
          duration: const Duration(milliseconds: 220),
        );
      }
    });
  }

  Future<void> _calculate() async {
    if (checkingWeight) return;
    final observe = ProductUsageScope.beginCalculation(context);
    if (widget.recordedWeight != null) {
      if (!weightApplied) {
        setState(() {
          result = null;
          error = 'Revisa y selecciona el peso registrado antes de calcular.';
        });
        observe?.call(UsageCalculationOutcome.blocked);
        return;
      }
      final snapshot = inputSnapshot;
      if (!await useRecordedWeight() || !mounted) return;
      if (!listEquals(snapshot, inputSnapshot)) {
        setState(() {
          result = null;
          error =
              'Los datos cambiaron durante la comprobación. Revísalos antes de calcular.';
        });
        return;
      }
    }
    try {
      if (preloadedPauta == null &&
          selectedProduct == null &&
          product.text.trim().isEmpty &&
          activeIngredient.text.trim().isEmpty) {
        throw const FormatException(
          'Indica el nombre comercial o el principio activo de la pauta.',
        );
      }
      final selectedUnit = unit;
      if (selectedUnit == null) {
        throw const FormatException(
          'Selecciona explícitamente la unidad del empaque antes de calcular.',
        );
      }
      if (!proportionalConfirmed) {
        throw const FormatException(
          'Confirma que el empaque indica una cantidad estrictamente '
          'proporcional al peso. Las tablas por bandas requieren otra regla.',
        );
      }
      if (species.text.trim().isEmpty ||
          route.text.trim().isEmpty ||
          frequency.text.trim().isEmpty) {
        throw const FormatException(
          'Indica especie, vía e intervalo que figuran en el empaque.',
        );
      }
      final dose = CommercialPackageDose(
        productName: product.text.trim().isNotEmpty
            ? product.text
            : activeIngredient.text,
        presentation: presentation.text,
        labelInstruction: labelWording.text,
        quantityOnLabel: positive(
          labelAmount,
          'la cantidad indicada en el empaque',
        ),
        forWeightKg: positive(perKg, 'los kg de referencia del empaque'),
        unit: selectedUnit,
      );
      final calculated = dose.calculate(
        positive(animalWeight, 'el peso del animal en kg'),
        tabletPartsAllowed:
            unit == CommercialPackageUnit.tablet && tabletSplitAllowedByLabel
            ? tabletParts
            : 1,
      );
      if (calculated.amount.display(places: 9) == '0') {
        throw const FormatException(
          'Cantidad inferior a la precisión disponible. Revisa el peso y la pauta.',
        );
      }
      setState(() {
        result = calculated;
        error = null;
      });
      observe?.call(UsageCalculationOutcome.result);
    } on FormatException catch (e) {
      setState(() {
        result = null;
        error = e.message;
      });
      observe?.call(UsageCalculationOutcome.blocked);
    }
  }

  Widget field(
    TextEditingController controller,
    String label, {
    bool numeric = false,
    String? helper,
    int maxLines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      readOnly:
          (controller == product && selectedProduct != null) ||
          (controller == animalWeight && widget.recordedWeight != null),
      maxLines: maxLines,
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: label,
        floatingLabelBehavior: label.length > 24
            ? FloatingLabelBehavior.always
            : FloatingLabelBehavior.auto,
        helperText: helper,
        helperMaxLines: 3,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => invalidate(controller),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          preloadedPauta == null
              ? 'Cálculo de dosis avanzado'
              : 'Pauta del empaque',
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        child: CalculatorSurface(
          id: 'manufacturer',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                preloadedPauta == null
                    ? 'Datos de la pauta'
                    : 'Dosificar según el empaque',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (preloadedPauta != null) ...[
                const SizedBox(height: 8),
                const VetNotice(
                  text: unvalidatedPautaNotice,
                  icon: VetIcons.alertOctagon,
                  kind: VetBadgeKind.danger,
                ),
              ],
              const SizedBox(height: 8),
              if (preloadedPauta != null)
                const Text(
                  'La pauta pertenece a la formulación y presentación específica '
                  'del laboratorio. No se sustituye por la dosis general del '
                  'principio activo.',
                ),
              if (preloadedPauta != null)
                const Text(
                  'Pauta precargada para revisión. Coteja todos los datos con '
                  'el empaque original antes de calcular.',
                ),
              if (preloadedPauta == null) ...[
                const SizedBox(height: 8),
                Text(
                  'Cálculo manual: sin dosis precargada del Vademécum. Escribe '
                  'el nombre comercial o el principio activo y transcribe la '
                  'posología de la fuente que estás usando.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              if (preloadedUnitMissing) ...[
                const SizedBox(height: 8),
                Text(
                  'La pauta precargada no declara una unidad de empaque '
                  'reconocida. Selecciona la unidad y escribe la cantidad del '
                  'empaque antes de calcular; no se asume mL.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 16),
              CalculatorSelectorCard(
                id: 'manufacturer',
                title: 'Producto del fabricante',
                child: OutlinedButton.icon(
                  onPressed: chooseProduct,
                  icon: const Icon(VetIcons.search),
                  label: const Text(
                    'Elegir producto del catálogo de fabricantes',
                  ),
                ),
              ),
              if (selectedProduct != null) ...[
                ManufacturerEvidence(product: selectedProduct!),
                if (preloadedPauta case final pauta?) ...[
                  const SizedBox(height: 8),
                  Card(
                    color: Theme.of(
                      context,
                    ).colorScheme.surfaceContainerHighest,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Pauta precargada (${pauta.id})',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          SelectableText(pauta.literal),
                          const Text(
                            'Sin verificar en la clínica. Confirma la '
                            'presentación, la especie y el peso antes de calcular.',
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const Text(
                  'Transcribe y confirma la pauta específica del fabricante. '
                  'La forma farmacéutica del índice no indica por sí sola la concentración ni la presentación.',
                ),
                TextButton(
                  onPressed: () => setState(() => selectProduct(null)),
                  child: const Text(
                    'Usar entrada manual sin ficha seleccionada',
                  ),
                ),
              ],
              Text(
                '1. Producto y presentación',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text('Indica el nombre comercial o el principio activo.'),
              const SizedBox(height: 12),
              field(product, 'Nombre comercial'),
              field(activeIngredient, 'Principio activo'),
              field(presentation, 'Presentación / concentración del empaque'),
              Text(
                '2. Pauta de la etiqueta',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              field(species, 'Especie indicada'),
              if (species.text.trim().isNotEmpty)
                SpeciesIcons(species: [species.text]),
              field(
                labelWording,
                'Posología literal del empaque',
                maxLines: 2,
                helper: 'Ejemplo aritmético ficticio: 1 tableta por 10 kg',
              ),
              field(route, 'Vía de administración indicada'),
              field(frequency, 'Intervalo o frecuencia indicada'),
              const SizedBox(height: 6),
              Text(
                '3. Peso y proporción',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              if (widget.recordedWeight case final source?) ...[
                Text(
                  '${source.patientName} · ${source.kg} kg · ${source.observedAt.toLocal()}\nPaciente: ${source.patientId} · Caso: ${source.caseId} · Medición: ${source.id}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                OutlinedButton(
                  onPressed: checkingWeight ? null : useRecordedWeight,
                  child: const Text('Usar peso registrado'),
                ),
                if (checkingWeight) const LinearProgressIndicator(),
              ],
              field(animalWeight, 'Peso del animal (kg)', numeric: true),
              field(
                labelAmount,
                'Cantidad indicada en el empaque',
                numeric: true,
              ),
              field(
                perKg,
                'Por cada cuántos kg',
                numeric: true,
                helper: 'Ejemplo: 10',
              ),
              DropdownButtonFormField<CommercialPackageUnit>(
                borderRadius: neuDropdownRadius(context),
                key: ValueKey((unit, preloadedUnitMissing)),
                initialValue: unit,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Unidad del empaque',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final u in CommercialPackageUnit.values)
                    DropdownMenuItem(value: u, child: Text(u.label)),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    if (unit != value) resetConfirmation();
                    unit = value;
                    preloadedUnitMissing = false;
                    result = null;
                    error = null;
                  });
                },
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: proportionalConfirmed,
                onChanged: (v) => setState(() {
                  proportionalConfirmed = v ?? false;
                  result = null;
                  error = null;
                }),
                title: const Text(
                  'La pauta del empaque es proporcional al peso',
                ),
                subtitle: const Text(
                  'No usar esta calculadora para dosis fijas por animal, '
                  'rangos de peso, escalas ni refuerzos vacunales.',
                ),
              ),
              if (unit == CommercialPackageUnit.tablet) ...[
                const Divider(),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: tabletSplitAllowedByLabel,
                  onChanged: (v) => setState(() {
                    tabletSplitAllowedByLabel = v ?? false;
                    result = null;
                    error = null;
                  }),
                  title: const Text('El empaque permite fraccionar la tableta'),
                  subtitle: const Text(
                    'Confirma que ESTA presentación permite dividirla '
                    '(ranura, recubrimiento, liberación y estabilidad). '
                    'No se autoriza partirla por el resultado del cálculo.',
                  ),
                ),
                if (tabletSplitAllowedByLabel)
                  DropdownButtonFormField<int>(
                    borderRadius: neuDropdownRadius(context),
                    key: ValueKey(tabletParts),
                    initialValue: tabletParts,
                    decoration: const InputDecoration(
                      labelText: 'Fracción mínima admitida por la etiqueta',
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 2, child: Text('Mitades (½)')),
                      DropdownMenuItem(value: 4, child: Text('Cuartos (¼)')),
                      DropdownMenuItem(value: 8, child: Text('Octavos (⅛)')),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setState(() {
                        tabletParts = value;
                        result = null;
                        error = null;
                      });
                    },
                  ),
              ],
              const SizedBox(height: 14),
              CalculatorActionButton.icon(
                id: 'manufacturer',
                onPressed: checkingWeight ? null : calculate,
                icon: const Icon(VetIcons.calculator),
                label: const Text('Calcular cantidad según empaque'),
              ),
              if (error != null)
                Padding(
                  key: _feedback,
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (result != null)
                Card(
                  key: _feedback,
                  margin: const EdgeInsets.only(top: 14),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cantidad aritmética del producto',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        if (preloadedPauta != null) ...[
                          const SizedBox(height: 8),
                          const VetNotice(
                            text: unvalidatedPautaNotice,
                            icon: VetIcons.alertOctagon,
                            kind: VetBadgeKind.danger,
                          ),
                        ],
                        const SizedBox(height: 8),
                        Text(
                          result!.quantityText,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        Text(
                          '${product.text.trim().isEmpty ? activeIngredient.text.trim() : product.text.trim()} · ${presentation.text.trim()} · ${species.text.trim()}',
                        ),
                        Text(
                          '${labelAmount.text.trim()} ${result!.unit.label} por ${perKg.text.trim()} kg × ${animalWeight.text.trim()} kg',
                        ),
                        if (result!.tablets?.fractionWarning != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              result!.tablets!.fractionWarning!,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                          ),
                        const SizedBox(height: 10),
                        const Text(
                          'No es una prescripción ni indica una administración. '
                          'El cálculo no ajusta la cantidad a una graduación o fracción disponible. Verifica '
                          'la ficha vigente, especie, vía, contraindicaciones, '
                          'duración y tiempos de retiro cuando apliquen.',
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
