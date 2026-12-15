import '../../../core/widgets/species_icons.dart';
import '../../../core/widgets/calculator_surface.dart';

import 'package:flutter/foundation.dart';

import '../../patients/domain/recorded_weight.dart';
import '../domain/manufacturer_catalog.dart';
import 'manufacturer_catalog_screen.dart';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/catalog.dart' show normalizeDoseSearch;
import 'dose_label_scanner_screen.dart'
    show DoseLabelReader, readDoseLabelOnDevice;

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
    this.catalog,
    this.pautas,
    this.labelReader,
    this.canal = const String.fromEnvironment('APP_CHANNEL'),
  });
  final RecordedPatientWeight? recordedWeight;
  final Future<bool> Function(RecordedPatientWeight)? validateRecordedWeight;
  final ManufacturerProduct? initialProduct;
  final ManufacturerPauta? initialPauta;
  final ManufacturerCatalog? catalog;
  final ManufacturerPautaCatalog? pautas;
  final DoseLabelReader? labelReader;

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

  final productSearch = TextEditingController();
  late final Future<ManufacturerCatalog> catalogLoading = widget.catalog == null
      ? ManufacturerCatalog.load()
      : Future.value(widget.catalog!);
  late final Future<ManufacturerPautaCatalog> pautaLoading =
      widget.pautas == null
      ? ManufacturerPautaCatalog.load()
      : Future.value(widget.pautas!);
  String recognizedLabel = '';
  String? scanError;
  bool scanning = false;
  bool showOcrMatches = false;
  bool get supportsScanner =>
      widget.labelReader != null ||
      (!kIsWeb &&
          const <TargetPlatform>{
            TargetPlatform.android,
            TargetPlatform.iOS,
          }.contains(defaultTargetPlatform));

  ManufacturerProduct? selectedProduct;
  ManufacturerPauta? preloadedPauta;
  bool preloadedUnitMissing = false;
  @override
  void initState() {
    super.initState();
    if (widget.initialProduct != null) selectProduct(widget.initialProduct);
    preloadPauta(widget.initialPauta);
  }

  void preloadPauta(ManufacturerPauta? pauta) {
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
    unit = CommercialPackageUnit.ml;
    result = null;
    error = null;
  }

  Future<void> scanLabel() async {
    if (scanning || !supportsScanner) return;
    setState(() {
      scanning = true;
      scanError = null;
    });
    final revision = generation;
    try {
      final source = await showModalBottomSheet<ImageSource>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(VetIcons.camera),
                title: const Text('Tomar foto de etiqueta'),
                onTap: () => Navigator.pop(context, ImageSource.camera),
              ),
              ListTile(
                leading: const Icon(VetIcons.image),
                title: const Text('Elegir imagen'),
                onTap: () => Navigator.pop(context, ImageSource.gallery),
              ),
            ],
          ),
        ),
      );
      if (!mounted || source == null || revision != generation) return;
      final text = await (widget.labelReader ?? readDoseLabelOnDevice)(source);
      if (!mounted || text == null || revision != generation) return;
      setState(() {
        recognizedLabel = text.trim();
        showOcrMatches = recognizedLabel.isNotEmpty;
        productSearch.clear();
        proportionalConfirmed = false;
        result = null;
        error = null;
        if (recognizedLabel.isEmpty) {
          scanError = 'No se encontró texto legible. Busca manualmente.';
        }
      });
    } catch (_) {
      if (mounted && revision == generation) {
        setState(
          () => scanError = 'No se pudo leer la etiqueta. Busca manualmente.',
        );
      }
    } finally {
      if (mounted) setState(() => scanning = false);
    }
  }

  Widget productPicker() {
    final query = productSearch.text.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: productSearch,
          decoration: InputDecoration(
            labelText: 'Buscar producto, fabricante o ingrediente',
            prefixIcon: const Icon(VetIcons.search),
            suffixIcon: IconButton(
              tooltip: 'Escanear etiqueta',
              onPressed: scanning || !supportsScanner ? null : scanLabel,
              icon: const Icon(VetIcons.camera),
            ),
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        if (scanning) const LinearProgressIndicator(),
        if (scanError != null) Text(scanError!),
        if (recognizedLabel.isNotEmpty) ...[
          const Text(
            'Texto reconocido (sin verificar). No se han completado dosis ni unidades.',
          ),
          ExpansionTile(
            title: const Text('Revisar lectura de etiqueta'),
            children: [SelectableText(recognizedLabel)],
          ),
          TextButton(
            onPressed: () => setState(() {
              recognizedLabel = '';
              showOcrMatches = false;
            }),
            child: const Text('Descartar lectura'),
          ),
        ],
        if (query.isNotEmpty || showOcrMatches)
          FutureBuilder<ManufacturerCatalog>(
            future: catalogLoading,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text(
                  'Catálogo no disponible. Continúa manualmente.',
                );
              }
              final catalog = snapshot.data;
              if (catalog == null) {
                return const Text('Buscando en el catálogo…');
              }
              final label = ' ${normalizeDoseSearch(recognizedLabel)} ';
              final matches = query.isNotEmpty
                  ? catalog.search(query)
                  : catalog.products.where((p) {
                      final name = normalizeDoseSearch(p.name).trim();
                      return name.length >= 4 && label.contains(' $name ');
                    }).toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${matches.length} coincidencias · elige la ficha exacta',
                  ),
                  for (final item in matches.take(12))
                    ListTile(
                      title: Text(item.name),
                      subtitle: Text('${item.manufacturer} · ${item.form}'),
                      onTap: () => setState(() {
                        selectProduct(item);
                        productSearch.clear();
                        showOcrMatches = false;
                      }),
                    ),
                  if (matches.length > 12)
                    const Text(
                      'Afina la búsqueda para ver otras coincidencias.',
                    ),
                ],
              );
            },
          ),
      ],
    );
  }

  Widget sourcePicker(ManufacturerProduct selected) =>
      FutureBuilder<ManufacturerPautaCatalog>(
        future: pautaLoading,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text(
              'No se pudieron abrir las pautas; puedes transcribir el empaque.',
            );
          }
          final catalog = snapshot.data;
          if (catalog == null) return const Text('Cargando pautas…');
          final choices = pautasVisibles(
            catalog.forProduct(selected.sourceUrl),
            canal: widget.canal,
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Fuentes y pautas de esta ficha'),
              if (choices.isEmpty)
                const Text('Sin pauta visible. Consulta la etiqueta original.'),
              for (final pauta in choices)
                ExpansionTile(
                  title: Text('${pauta.species} · ${pauta.presentation}'),
                  subtitle: Text('${pauta.reviewStatus.label} · ${pauta.id}'),
                  children: [
                    SelectableText(pauta.literal),
                    SelectableText('Fuente: ${pauta.evidenceUrl}'),
                    if (pauta.evidenceSection.isNotEmpty)
                      Text(pauta.evidenceSection),
                    if (pauta.canCalculate &&
                        pauta.calculator == PautaCalculator.package &&
                        mostrarPautasSinRevisar(widget.canal) &&
                        widget.recordedWeight == null)
                      OutlinedButton(
                        onPressed: () => setState(() {
                          selectProduct(selected);
                          preloadPauta(pauta);
                        }),
                        child: const Text('Elegir esta pauta del empaque'),
                      )
                    else
                      const Text(
                        'Solo consulta en este flujo. No se precarga.',
                      ),
                  ],
                ),
            ],
          );
        },
      );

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
    activeIngredient.text,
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
        error = 'El peso registrado ya no se pudo comprobar. Revisa el paciente y la medición antes de continuar.';
      }
    });
    return valid;
  }

  @override
  void dispose() {
    generation++;
    for (final c in [
      productSearch,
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
          error = 'Los datos cambiaron durante la comprobación. Revísalos antes de calcular.';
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
      if (preloadedUnitMissing) {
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
                child: Material(
                  type: MaterialType.transparency,
                  child: productPicker(),
                ),
              ),
              if (selectedProduct != null) ...[
                sourcePicker(selectedProduct!),
                ExpansionTile(
                  title: const Text('Detalles y fuentes del producto'),
                  children: [ManufacturerEvidence(product: selectedProduct!)],
                ),
                if (preloadedPauta case final pauta?) ...[
                  const SizedBox(height: 8),
                  Card(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest,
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
                  onPressed: () => setState(() {
                    selectProduct(null);
                    productSearch.clear();
                    recognizedLabel = '';
                    showOcrMatches = false;
                  }),
                  child: const Text(
                    'Usar entrada manual sin ficha seleccionada',
                  ),
                ),
              ],
              field(product, 'Nombre comercial'),
              field(activeIngredient, 'Principio activo'),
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
                key: ValueKey((unit, preloadedUnitMissing)),
                initialValue: preloadedUnitMissing ? null : unit,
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
