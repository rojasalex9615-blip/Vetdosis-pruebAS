import '../../../core/widgets/species_icons.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../domain/manufacturer_catalog.dart';
import '../domain/manufacturer_pauta.dart';
import '../domain/manufacturer_selection.dart';
import '../domain/pauta_dose_plan.dart';
import '../domain/pauta_review_gate.dart';
import 'manufacturer_pauta_section.dart';
import 'commercial_package_dose_screen.dart';
import 'pauta_dose_calculator_screen.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';

class ManufacturerEvidence extends StatelessWidget {
  const ManufacturerEvidence({super.key, required this.product});
  final ManufacturerProduct product;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(product.name, style: Theme.of(context).textTheme.titleLarge),
      Text(product.manufacturer),
      Text('Forma: ${product.form}'),
      Text('Ingredientes del índice: ${product.ingredients}'),
      Text('Investigación Grok: ${product.researchStatus}'),
      const Text(
        'Confirma que la ficha corresponde a la especie, concentración, presentación y vía del producto que usarás.',
      ),
      SelectableText(product.notes),
      TextButton(
        onPressed: () => launchUrl(
          Uri.parse(product.sourceUrl),
          mode: LaunchMode.externalApplication,
        ),
        child: const Text('Abrir ficha original PLM'),
      ),
      SelectableText(product.sourceUrl),
      ExpansionTile(
        title: const Text('Informe y fuentes de investigación'),
        children: [
          const Text(
            'El informe puede incluir otros productos. Usa únicamente la pauta de esta ficha y presentación.',
          ),
          SelectableText(product.reportText),
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse(product.reportUrl),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('Abrir informe en Drive'),
          ),
        ],
      ),
    ],
  );
}

class ManufacturerCatalogScreen extends StatefulWidget {
  const ManufacturerCatalogScreen({
    super.key,
    this.selectOnly = false,
    this.canCalculate = false,
    this.canCalculateAgent = true,
    this.catalog,
    this.pautas,
  });
  final bool selectOnly, canCalculate, canCalculateAgent;
  final ManufacturerCatalog? catalog;
  final ManufacturerPautaCatalog? pautas;
  @override
  State<ManufacturerCatalogScreen> createState() =>
      _ManufacturerCatalogScreenState();
}

class _ManufacturerCatalogScreenState extends State<ManufacturerCatalogScreen> {
  late final Future<ManufacturerCatalog> loading = widget.catalog == null
      ? ManufacturerCatalog.load()
      : Future.value(widget.catalog!);
  late final Future<ManufacturerPautaCatalog> pautaLoading =
      widget.pautas == null
      ? ManufacturerPautaCatalog.load()
      : Future.value(widget.pautas!);
  String query = '';
  int limit = 20;

  /// Elige la pauta exacta que acompañará al producto.
  ///
  /// Con una sola pauta de empaque no hay nada que preguntar. Con varias se
  /// abre la ficha para que el MVZ elija especie e indicación; nunca se toma la
  /// primera, porque FLUNIVET, por ejemplo, duplica la dosis en porcino.
  Future<ManufacturerProductSelection?> _selectionFor(
    BuildContext context,
    ManufacturerProduct product,
  ) async {
    ManufacturerPautaCatalog? catalog;
    try {
      catalog = await pautaLoading;
    } catch (_) {
      catalog = null;
    }
    if (!context.mounted) return null;
    final options = catalog == null
        ? const <ManufacturerPauta>[]
        : distinctPackagePautas(
            pautasVisibles(catalog.forProduct(product.sourceUrl)),
          );
    if (options.length <= 1) {
      return ManufacturerProductSelection(
        product,
        pauta: options.isEmpty ? null : options.single,
      );
    }
    return Navigator.push<ManufacturerProductSelection>(
      context,
      MaterialPageRoute(
        builder: (_) => _ManufacturerProductDetail(
          product: product,
          canCalculate: true,
          canCalculateAgent: true,
          pautas: Future.value(catalog),
          selectOnly: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Catálogo de fabricantes')),
    body: FutureBuilder<ManufacturerCatalog>(
      future: loading,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('No se pudo abrir el catálogo comercial.'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final catalog = snapshot.data!;
        final matches = catalog.search(query);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              '${catalog.products.length} fichas comerciales · investigación Grok',
            ),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Buscar producto, laboratorio o ingrediente',
              ),
              onChanged: (value) => setState(() {
                query = value;
                limit = 20;
              }),
            ),
            Text('${matches.length} resultados'),
            if (matches.isEmpty) const Text('No hay coincidencias.'),
            for (final product in matches.take(limit))
              Card(
                child: ListTile(
                  title: Text(product.name),
                  subtitle: Text('${product.manufacturer}\n${product.form}'),
                  onTap: () async {
                    if (widget.selectOnly) {
                      final selection = await _selectionFor(context, product);
                      if (selection != null && context.mounted) {
                        Navigator.pop(context, selection);
                      }
                      return;
                    }
                    Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => _ManufacturerProductDetail(
                          product: product,
                          canCalculate: widget.canCalculate,
                          canCalculateAgent: widget.canCalculateAgent,
                          pautas: pautaLoading,
                        ),
                      ),
                    );
                  },
                ),
              ),
            if (limit < matches.length)
              TextButton(
                onPressed: () => setState(() => limit += 20),
                child: const Text('Mostrar más'),
              ),
            ExpansionTile(
              title: const Text('Historial de investigación'),
              children: [SelectableText(catalog.historyText)],
            ),
          ],
        );
      },
    ),
  );
}

/// Detalle de una ficha comercial con sus pautas documentadas.
///
/// El nombre comercial y la posología del empaque pertenecen a la calculadora
/// de empaque; por eso el botón solo aparece con una pauta proporcional al peso
/// en unidad de empaque y sin avisos. La dosis en mg/kg se muestra y se marca
/// para la calculadora por agente farmacéutico, que exige un fármaco verificado
/// del catálogo general (hoy vacío): no se precarga desde aquí.
class _ManufacturerProductDetail extends StatelessWidget {
  const _ManufacturerProductDetail({
    required this.product,
    required this.canCalculate,
    required this.canCalculateAgent,
    required this.pautas,
    this.selectOnly = false,
  });
  final ManufacturerProduct product;
  final bool canCalculate, canCalculateAgent;
  final Future<ManufacturerPautaCatalog> pautas;

  /// Cuando la ficha se abrió desde la calculadora, elegir una pauta devuelve
  /// la selección a quien espera; no abre otra pantalla encima.
  final bool selectOnly;

  void _choose(BuildContext context, ManufacturerPauta? pauta) {
    if (selectOnly) {
      Navigator.pop(
        context,
        ManufacturerProductSelection(product, pauta: pauta),
      );
      return;
    }
    if (pauta == null) return;
    final plan = PautaDosePlan.from(pauta);
    if (plan.kind == PautaDoseKind.proportional &&
        pauta.calculator == PautaCalculator.agent &&
        !canCalculateAgent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tu rol comprueba el empaque; la dosis por agente la calcula '
            'el MVZ o la administración.',
          ),
        ),
      );
      return;
    }
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            pauta.calculator == PautaCalculator.package && pauta.canCalculate
            ? CommercialPackageDoseScreen(
                initialProduct: product,
                initialPauta: pauta,
              )
            : PautaDoseCalculatorScreen(pauta: pauta),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(product.name)),
    body: FutureBuilder<ManufacturerPautaCatalog>(
      future: pautas,
      builder: (context, snapshot) {
        final catalog = snapshot.data;
        final delProducto = pautasVisibles(
          catalog?.forProduct(product.sourceUrl) ?? const [],
        );
        final distintas = distinctPautas(delProducto);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ManufacturerEvidence(product: product),
            const Divider(),
            if (snapshot.hasError)
              const Text(
                'No se pudieron abrir las pautas. Usa la posología del empaque.',
              )
            else if (catalog == null)
              const Center(child: CircularProgressIndicator())
            else if (!mostrarPautasSinRevisar())
              const Text(
                'Las pautas del fabricante están pendientes de revisión '
                'clínica: esta versión no las muestra.',
              )
            else ...[
              if (canCalculate && distintas.isNotEmpty) ...[
                const SizedBox(height: 8),
                // Con una sola pauta no hay nada que elegir. Con varias se pide
                // la especie: elegir la primera precargaba la dosis de otra
                // especie (FLUNIVET da 1 mL/45 kg en bovino y 2 mL/45 kg en
                // porcino, el doble).
                if (distintas.length == 1)
                  FilledButton.icon(
                    icon: const Icon(VetIcons.calculator),
                    label: Text(
                      selectOnly
                          ? 'Usar esta pauta en la calculadora'
                          : pautaCanBeCalculated(distintas.single)
                          ? 'Calcular según el empaque'
                          : 'Ver pauta del fabricante',
                    ),
                    onPressed: () => _choose(context, distintas.single),
                  )
                else ...[
                  const VetNotice(
                    text:
                        'Este producto tiene una pauta distinta por especie. '
                        'Elige la del animal que vas a tratar.',
                    icon: VetIcons.alertOctagon,
                    kind: VetBadgeKind.danger,
                  ),
                  for (final pauta in distintas)
                    OutlinedButton.icon(
                      icon: SpeciesIcons(species: [pauta.species]),
                      label: Text(
                        '${pauta.species.isEmpty ? 'Especie sin indicar' : pauta.species}'
                        ' · ${pauta.doseAmount} ${pauta.doseUnit} ${pauta.doseReference}'
                        '${pautaCanBeCalculated(pauta) ? '' : ' · ver pauta'}',
                      ),
                      onPressed: () => _choose(context, pauta),
                    ),
                ],
              ] else if (selectOnly) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(VetIcons.medicineBottle),
                  label: const Text('Usar solo la ficha del producto'),
                  onPressed: () => _choose(context, null),
                ),
              ],
              ManufacturerPautaSection(
                pautas: delProducto,
                onCalculate: canCalculate
                    ? (pauta) => _choose(context, pauta)
                    : null,
                canOpenPauta: (pauta) {
                  final plan = PautaDosePlan.from(pauta);
                  if (plan.kind == PautaDoseKind.proportional &&
                      pauta.calculator == PautaCalculator.agent) {
                    return canCalculateAgent;
                  }
                  return canCalculate;
                },
              ),
            ],
          ],
        );
      },
    ),
  );
}
