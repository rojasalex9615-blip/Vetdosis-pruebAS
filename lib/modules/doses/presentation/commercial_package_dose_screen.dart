import '../../../core/widgets/species_icons.dart';
import '../../../core/widgets/calculator_surface.dart';
import 'package:flutter/foundation.dart';
import '../../patients/domain/recorded_weight.dart';
import '../domain/manufacturer_catalog.dart';
import 'manufacturer_catalog_screen.dart';
import 'package:flutter/material.dart';

import '../domain/commercial_package_dose.dart';
import '../domain/manufacturer_pauta.dart';
import '../domain/manufacturer_selection.dart';
import '../domain/pauta_dose_plan.dart';
import '../domain/quantity.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';
import 'pauta_dose_calculator_screen.dart';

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
  });
  final RecordedPatientWeight? recordedWeight;
  final Future<bool> Function(RecordedPatientWeight)? validateRecordedWeight;
  final ManufacturerProduct? initialProduct;
  final ManufacturerPauta? initialPauta;

  @override
  State<CommercialPackageDoseScreen> createState() =>
      _CommercialPackageDoseScreenState();
}

class _CommercialPackageDoseScreenState
    extends State<CommercialPackageDoseScreen> {
  final product = TextEditingController();
  final presentation = TextEditingController();
  final labelWording = TextEditingController();
  final species = TextEditingController();
  final route = TextEditingController();
  final frequency = TextEditingController();
  final animalWeight = TextEditingController();
  final labelAmount = TextEditingController();
  final perKg = TextEditingController();

  ManufacturerProduct? selectedProduct;

  /// Pauta completa elegida, aunque el canal no permita precargar la dosis.
  /// Se conserva para mostrar especie, vía, intervalo, unidad, fuente y estado.
  ManufacturerPauta? pautaContext;
  ManufacturerPauta? preloadedPauta;
  @override
  void initState() {
    super.initState();
    selectProduct(widget.initialProduct, pauta: widget.initialPauta);
  }

  void selectProduct(ManufacturerProduct? value, {ManufacturerPauta? pauta}) {
    generation++;
    checkingWeight = false;
    weightApplied = false;
    selectedProduct = value;
    for (final c in [
      product,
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
    product.text = value?.name ?? pauta?.productName ?? '';
    proportionalConfirmed = false;
    pautaContext = pauta;
    preloadedPauta = null;
    tabletSplitAllowedByLabel = false;
    tabletParts = 2;
    unit = CommercialPackageUnit.ml;
    result = null;
    error = null;

    if (pauta == null) return;
    // Los datos descriptivos se conservan siempre. La dosis numérica se
    // precarga cuando el MVZ elige una pauta proporcional al peso; el aviso de
    // dato sin revisar y la confirmación explícita siguen siendo obligatorios.
    presentation.text = pauta.presentation;
    species.text = pauta.species;
    route.text = pauta.route;
    frequency.text = pauta.interval;
    labelWording.text = pauta.literal;
    if (!pauta.canCalculate) return;
    final ref = pauta.weightReference!;
    preloadedPauta = pauta;
    perKg.text = ref.kg;
    labelAmount.text = ref.amount;
    unit = _unitForPauta(pauta) ?? CommercialPackageUnit.ml;
  }

  CommercialPackageUnit? _unitForPauta(ManufacturerPauta pauta) {
    final value = pauta.doseUnit.trim().toLowerCase();
    if (const {'ml', 'mililitros', 'cc'}.contains(value)) {
      return CommercialPackageUnit.ml;
    }
    if (const {
      'tableta',
      'comprimido',
      'comprimido(s) o fracción',
    }.contains(value)) {
      return CommercialPackageUnit.tablet;
    }
    if (const {'cápsula', 'cápsula(s)'}.contains(value)) {
      return CommercialPackageUnit.capsule;
    }
    if (const {'sobre', 'sobres', 'g (sobre)'}.contains(value)) {
      return CommercialPackageUnit.sachet;
    }
    if (value == 'g') return CommercialPackageUnit.gram;
    if (value == 'mg') return CommercialPackageUnit.milligram;
    if (value == 'ui') return CommercialPackageUnit.internationalUnits;
    return null;
  }

  Future<void> chooseProduct() async {
    final next = await Navigator.push<ManufacturerProductSelection>(
      context,
      MaterialPageRoute(
        builder: (_) => const ManufacturerCatalogScreen(selectOnly: true),
      ),
    );
    if (!mounted || next == null) return;
    final pauta = next.pauta;
    if (pauta != null) {
      final plan = PautaDosePlan.from(pauta);
      if (plan.kind != PautaDoseKind.proportional ||
          pauta.calculator != PautaCalculator.package) {
        Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) => PautaDoseCalculatorScreen(pauta: pauta),
          ),
        );
        return;
      }
    }
    setState(() => selectProduct(next.product, pauta: pauta));
  }

  CommercialPackageUnit unit = CommercialPackageUnit.ml;
  bool proportionalConfirmed = false;
  bool tabletSplitAllowedByLabel = false;
  int tabletParts = 2;
  CommercialPackageResult? result;
  String? error;
  bool checkingWeight = false, weightApplied = false;
  int generation = 0;
  List<Object> get inputSnapshot => [
    product.text,
    presentation.text,
    labelWording.text,
    species.text,
    route.text,
    frequency.text,
    animalWeight.text,
    labelAmount.text,
    perKg.text,
    unit.name,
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

  void invalidate() {
    if (result == null && error == null) return;
    setState(() {
      result = null;
      error = null;
    });
  }

  Future<void> calculate() async {
    if (checkingWeight) return;
    if (widget.recordedWeight != null) {
      if (!weightApplied) {
        setState(() {
          result = null;
          error = 'Revisa y selecciona el peso registrado antes de calcular.';
        });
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
        productName: product.text,
        presentation: presentation.text,
        labelInstruction: labelWording.text,
        quantityOnLabel: Quantity.parse(labelAmount.text),
        forWeightKg: Quantity.parse(perKg.text),
        unit: unit,
      );
      final calculated = dose.calculate(
        Quantity.parse(animalWeight.text),
        tabletPartsAllowed:
            unit == CommercialPackageUnit.tablet && tabletSplitAllowedByLabel
            ? tabletParts
            : 1,
      );
      setState(() {
        result = calculated;
        error = null;
      });
    } on FormatException catch (e) {
      setState(() {
        result = null;
        error = e.message;
      });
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
        helperText: helper,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => invalidate(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Vademécum comercial')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        child: CalculatorSurface(
          id: 'manufacturer',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Dosificar según el empaque',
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
              const Text(
                'La pauta pertenece a la formulación y presentación específica '
                'del laboratorio. No se sustituye por la dosis general del '
                'principio activo. La dosis se precarga solo cuando eliges una '
                'pauta proporcional y siempre requiere tu confirmación.',
              ),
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
              if (selectedProduct != null)
                ManufacturerEvidence(product: selectedProduct!),
              if (pautaContext case final pauta?) ...[
                const SizedBox(height: 8),
                _PreservedPautaCard(
                  pauta: pauta,
                  preloaded: preloadedPauta != null,
                ),
              ],
              if (selectedProduct != null || pautaContext != null) ...[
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
              field(product, 'Nombre comercial'),
              field(presentation, 'Presentación / concentración del empaque'),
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
                key: ValueKey(unit),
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
                    unit = value;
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
                          'No se redondean tabletas ni volúmenes. Verifica '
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

/// Conserva la pauta completa aunque el canal no permita precargar la dosis.
/// El texto literal y la fuente son la referencia; la calculadora no los
/// reescribe ni los promedia con otra pauta.
class _PreservedPautaCard extends StatelessWidget {
  const _PreservedPautaCard({required this.pauta, required this.preloaded});

  final ManufacturerPauta pauta;
  final bool preloaded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final source = [
      if (pauta.evidenceUrl.isNotEmpty) pauta.evidenceUrl,
      if (pauta.evidenceSection.isNotEmpty) pauta.evidenceSection,
      if (pauta.consultedAt.isNotEmpty) 'consultado ${pauta.consultedAt}',
    ].join(' · ');
    return Card(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Pauta conservada (${pauta.id})',
              style: theme.textTheme.titleSmall,
            ),
            Text('${pauta.productName} · ${pauta.manufacturer}'),
            Text('Presentación: ${pauta.presentation}'),
            Text('Especie: ${pauta.species}'),
            if (pauta.route.isNotEmpty) Text('Vía: ${pauta.route}'),
            if (pauta.interval.isNotEmpty) Text('Intervalo: ${pauta.interval}'),
            if (pauta.doseAmount.isNotEmpty)
              Text(
                'Dosis publicada: ${pauta.doseAmount} ${pauta.doseUnit} '
                '${pauta.doseReference}',
              ),
            if (source.isNotEmpty)
              Text('Fuente: $source', style: theme.textTheme.bodySmall),
            if (pauta.state.isNotEmpty)
              Text(
                'Estado: ${pauta.state} · sin verificar en la clínica',
                style: theme.textTheme.bodySmall,
              ),
            if (pauta.warnings.isNotEmpty)
              Text(
                'Revisar integridad: ${pauta.warnings.join(' · ')}',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            const SizedBox(height: 6),
            SelectableText(pauta.literal),
            if (!preloaded) ...[
              const SizedBox(height: 8),
              const VetNotice(
                text:
                    'La pauta se conserva para consulta, pero no se precarga: '
                    'revisa el texto y transcribe la dosis si el empaque la indica.',
                icon: VetIcons.alertOctagon,
                kind: VetBadgeKind.danger,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
