import '../../../vet_ui/vet_theme.dart';
import '../../../core/widgets/neu_depth_action.dart';
import '../../../core/widgets/glass_surface.dart';
import 'medication_identity.dart';
import 'package:flutter/material.dart';

import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_components.dart';
import '../domain/catalog.dart';
import '../domain/manufacturer_pauta.dart';
import '../domain/pauta_review_gate.dart';
import '../domain/pauta_dose_plan.dart';
import 'pauta_dose_calculator_screen.dart';
import 'commercial_package_dose_screen.dart';
import 'manufacturer_pauta_section.dart';

/// Vademécum por principio activo: índice de agentes de las pautas.
///
/// Es la vista de consulta de la calculadora por agente farmacéutico (mg/kg).
/// No convierte una mezcla comercial en una dosis: dice qué marcas contienen
/// cada principio activo y qué pautas lo mencionan. Tiene su propia búsqueda y
/// su filtro de especie: no comparte estado con el vademécum comercial.
class VademecumDrugView extends StatefulWidget {
  const VademecumDrugView({
    super.key,
    required this.pautas,
    this.query = '',
    this.canCalculate = false,
    this.onOpenDrugCalculator,
  });
  final List<ManufacturerPauta> pautas;

  /// Búsqueda con la que abre la vista. Después manda el campo de la pantalla.
  final String query;

  final bool canCalculate;
  final VoidCallback? onOpenDrugCalculator;

  @override
  State<VademecumDrugView> createState() => _VademecumDrugViewState();
}

class _VademecumDrugViewState extends State<VademecumDrugView> {
  late String _query = widget.query;
  String _especie = 'Todas';
  bool _verTodo = false;

  @override
  void didUpdateWidget(VademecumDrugView old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _query = widget.query;
  }

  void _cambiarEspecie(String especie) => setState(() {
    _especie = especie;
    _verTodo = false;
  });

  @override
  Widget build(BuildContext context) {
    final porEspecie = [
      for (final p in widget.pautas)
        if (pautaDeEspecie(p, _especie)) p,
    ];
    final index = indexByIngredient(porEspecie);
    final needle = normalizeDoseSearch(_query);
    final matches = needle.isEmpty
        ? index
        : index
              .where((i) => normalizeDoseSearch(i.name).contains(needle))
              .toList();
    final adelanto = needle.isEmpty ? 15 : 40;
    final shown = _verTodo ? matches : matches.take(adelanto).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          decoration: const InputDecoration(
            labelText: 'Buscar principio activo',
            prefixIcon: Icon(VetIcons.search),
          ),
          onChanged: (value) => setState(() {
            _query = value;
            _verTodo = false;
          }),
        ),
        const SizedBox(height: 8),
        SpeciesFilter(
          pautas: widget.pautas,
          seleccion: _especie,
          onChanged: _cambiarEspecie,
        ),
        const SizedBox(height: 8),
        Text(
          '${index.length} principios activos en ${porEspecie.length} pautas '
          'del fabricante',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const Text(
          'Consulta por principio activo: qué marcas lo contienen y en qué '
          'especie. La dosis en mg/kg se calcula en la calculadora por agente '
          'farmacéutico con el catálogo verificado.',
        ),
        if (widget.onOpenDrugCalculator != null) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: widget.onOpenDrugCalculator,
            icon: const Icon(VetIcons.calculator),
            label: const Text('Abrir calculadora por agente farmacéutico'),
          ),
        ],
        const SizedBox(height: 8),
        if (needle.isEmpty && index.isNotEmpty)
          Text(
            'Mostrando ${shown.length} de ${index.length}, los de más pautas '
            'primero. Escribe para buscar.',
          ),
        if (needle.isNotEmpty) Text('${matches.length} resultados'),
        if (matches.isEmpty && needle.isNotEmpty)
          const Text('No hay principios activos que coincidan.'),
        for (final ingredient in shown)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: VetCard(
              accent: useDarkNeuGlass(context) ? VetColors.turquoise : null,
              glassPanel: true,
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: const MedicationIcon(),
                title: Text(
                  ingredient.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                subtitle: Text(_marcas(ingredient)),
                isThreeLine: true,
                trailing: const Icon(VetIcons.chevronRight),
                onTap: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PautaListScreen(
                      title: ingredient.name,
                      subtitle:
                          'Principio activo · ${ingredient.products.length} '
                          'marca(s)',
                      pautas: ingredient.pautas,
                      canCalculate: widget.canCalculate,
                      onOpenDrugCalculator: widget.onOpenDrugCalculator,
                    ),
                  ),
                ),
              ),
            ),
          ),
        if (matches.length > shown.length)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextButton(
              onPressed: () => setState(() => _verTodo = true),
              child: Text('Ver los ${matches.length} principios activos'),
            ),
          ),
      ],
    );
  }

  /// «3 pauta(s) · 2 producto(s)» y las primeras marcas, para que el nombre
  /// comercial aparezca junto al principio activo y no solo dentro de la ficha.
  String _marcas(ManufacturerIngredient ingredient) {
    final productos = ingredient.products.toList()..sort();
    final muestra = productos.take(2).join(', ');
    final resto = productos.length - 2;
    final marcas = resto > 0 ? '$muestra y $resto más' : muestra;
    return '${ingredient.pautas.length} pauta(s) · '
        '${productos.length} producto(s)\n$marcas';
  }
}

/// Vademécum por nombre comercial: productos con sus pautas.
///
/// Es la vista de consulta de la calculadora de dosis de empaque (mL,
/// tableta o sobre por kg). La calculadora solo aparece con una pauta
/// proporcional al peso y sin avisos de integridad.
class VademecumCommercialView extends StatefulWidget {
  const VademecumCommercialView({
    super.key,
    required this.pautas,
    this.query = '',
    this.canCalculate = false,
    this.reviewFilter,
  });
  final List<ManufacturerPauta> pautas;

  /// Búsqueda con la que abre la vista. Después manda el campo de la pantalla.
  final String query;

  final bool canCalculate;

  /// `null` muestra todas; validada o pendiente filtra la lista.
  final CatalogReviewStatus? reviewFilter;

  @override
  State<VademecumCommercialView> createState() =>
      _VademecumCommercialViewState();
}

class _VademecumCommercialViewState extends State<VademecumCommercialView> {
  late String _query = widget.query;
  String _especie = 'Todas';
  bool _verTodo = false;

  void _openGroup(_ProductGroup group) => Navigator.push<void>(
    context,
    MaterialPageRoute(
      builder: (_) => PautaListScreen(
        title: group.name,
        subtitle: group.manufacturer,
        pautas: group.pautas,
        canCalculate: widget.canCalculate,
      ),
    ),
  );

  ManufacturerPauta? _singlePackagePauta(_ProductGroup group) {
    final candidates = group.pautas.where(
      (p) => p.canCalculate && p.calculator == PautaCalculator.package,
    );
    return candidates.length == 1 ? candidates.single : null;
  }

  @override
  void didUpdateWidget(VademecumCommercialView old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query) _query = widget.query;
  }

  void _cambiarEspecie(String especie) => setState(() {
    _especie = especie;
    _verTodo = false;
  });

  List<_ProductGroup> _groups(String needle) {
    final map = <String, _ProductGroup>{};
    for (final pauta in widget.pautas) {
      if (widget.reviewFilter != null &&
          pauta.reviewStatus != widget.reviewFilter) {
        continue;
      }
      if (!pautaDeEspecie(pauta, _especie)) continue;
      final key = '${pauta.productName}|${pauta.manufacturer}';
      if (needle.isNotEmpty &&
          !normalizeDoseSearch(
            '${pauta.productName} ${pauta.manufacturer} ${pauta.ingredients}',
          ).contains(needle)) {
        continue;
      }
      map
          .putIfAbsent(
            key,
            () => _ProductGroup(pauta.productName, pauta.manufacturer),
          )
          .pautas
          .add(pauta);
    }
    final result = map.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.reviewFilter == null
        ? widget.pautas
        : widget.pautas
              .where((p) => p.reviewStatus == widget.reviewFilter)
              .toList(growable: false);
    final needle = normalizeDoseSearch(_query);
    final all = _groups(needle);
    final adelanto = needle.isEmpty ? 20 : 40;
    final shown = _verTodo ? all : all.take(adelanto).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          key: ValueKey(widget.query),
          initialValue: _query,
          decoration: const InputDecoration(
            labelText: 'Buscar marca',
            helperMaxLines: 3,
            helperText: 'También por laboratorio o principio activo.',
            prefixIcon: Icon(VetIcons.search),
          ),
          onChanged: (value) => setState(() {
            _query = value;
            _verTodo = false;
          }),
        ),
        const SizedBox(height: 8),
        SpeciesFilter(
          pautas: filtered,
          seleccion: _especie,
          onChanged: _cambiarEspecie,
        ),
        const SizedBox(height: 8),
        GlassSurface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${all.length} productos comerciales · ${filtered.length} pautas',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Consulta por nombre comercial: qué contiene la marca y qué pautas '
                'indica el fabricante. El texto literal manda; la calculadora de '
                'empaque solo precarga reglas proporcionales.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (needle.isEmpty && all.isNotEmpty)
          Text(
            'Mostrando ${shown.length} de ${all.length}, en orden alfabético. '
            'Escribe para buscar.',
          ),
        if (needle.isNotEmpty) Text('${all.length} resultados'),
        if (all.isEmpty && needle.isNotEmpty)
          const Text('No hay productos que coincidan.'),
        for (final group in shown)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: VetCard(
              accent: useDarkNeuGlass(context) ? VetColors.lilac : null,
              glassPanel: true,
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const MedicationIcon(commercial: true),
                    title: Text(
                      group.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    subtitle: Text(
                      '${group.manufacturer}\n'
                      '${group.pautas.length} pauta(s) · '
                      '${group.pautas.first.ingredients}',
                    ),
                    isThreeLine: true,
                    onTap: () => _openGroup(group),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Wrap(
                      spacing: 8,
                      children: [
                        NeuDepthAction(
                          secondary: true,
                          icon: const Icon(VetIcons.book),
                          label: const Text('Ver ficha completa'),
                          onPressed: () => _openGroup(group),
                        ),
                        if (widget.canCalculate &&
                            _singlePackagePauta(group) != null)
                          OutlinedButton.icon(
                            icon: const Icon(VetIcons.calculator),
                            label: const Text('Calcular dosis'),
                            onPressed: () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => CommercialPackageDoseScreen(
                                  initialPauta: _singlePackagePauta(group),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (all.length > shown.length)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextButton(
              onPressed: () => setState(() => _verTodo = true),
              child: Text('Ver los ${all.length} productos'),
            ),
          ),
      ],
    );
  }
}

/// Filtro por especie. Cuenta las pautas de cada grupo y solo enseña los que
/// aparecen en el archivo, para no llenar la fila de ceros.
class SpeciesFilter extends StatelessWidget {
  const SpeciesFilter({
    super.key,
    required this.pautas,
    required this.seleccion,
    required this.onChanged,
  });

  final List<ManufacturerPauta> pautas;
  final String seleccion;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final conteo = <String, int>{};
    for (final pauta in pautas) {
      for (final grupo in gruposDeEspecie(pauta.species)) {
        conteo[grupo] = (conteo[grupo] ?? 0) + 1;
      }
    }
    final grupos = [
      'Todas',
      ...especiesDelVademecum.where((g) => (conteo[g] ?? 0) > 0),
      if ((conteo['Sin especificar'] ?? 0) > 0) 'Sin especificar',
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          for (final grupo in grupos)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(
                  grupo == 'Todas'
                      ? 'Todas (${pautas.length})'
                      : '$grupo (${conteo[grupo]})',
                ),
                selected: seleccion == grupo,
                onSelected: (_) => onChanged(grupo),
              ),
            ),
        ],
      ),
    );
  }
}

class _ProductGroup {
  _ProductGroup(this.name, this.manufacturer);
  final String name, manufacturer;
  final List<ManufacturerPauta> pautas = [];
}

/// Detalle de pautas de un principio activo o de un producto comercial.
class PautaListScreen extends StatelessWidget {
  const PautaListScreen({
    super.key,
    required this.title,
    required this.pautas,
    this.subtitle,
    this.canCalculate = false,
    this.onOpenDrugCalculator,
    this.canal = const String.fromEnvironment('APP_CHANNEL'),
  });
  final String title;
  final String? subtitle;
  final List<ManufacturerPauta> pautas;
  final bool canCalculate;
  final VoidCallback? onOpenDrugCalculator;

  /// Canal de distribución. Se inyecta para poder probar el aislamiento sin
  /// cambiar la compilación; en producción vale `APP_CHANNEL`.
  final String canal;

  /// Solo cuando hay exactamente una pauta de empaque. Con varias, el botón
  /// general elegía la primera y podía precargar la dosis de otra especie; en
  /// ese caso se usan los botones por pauta de abajo.
  ManufacturerPauta? get _singlePackagePauta {
    final candidates = pautas.where(
      (p) => p.canCalculate && p.calculator == PautaCalculator.package,
    );
    return candidates.length == 1 ? candidates.single : null;
  }

  /// La pauta de empaque abre el formulario completo reutilizable con la pauta
  /// exacta; los demás esquemas conservan el motor de planes.
  void _openPauta(BuildContext context, ManufacturerPauta pauta) {
    final Widget screen =
        pauta.canCalculate && pauta.calculator == PautaCalculator.package
        ? CommercialPackageDoseScreen(initialPauta: pauta, canal: canal)
        : PautaDoseCalculatorScreen(pauta: pauta, canal: canal);
    Navigator.push<void>(context, MaterialPageRoute(builder: (_) => screen));
  }

  bool get _hasAgentPauta => pautas.any(
    (p) => p.canCalculate && p.calculator == PautaCalculator.agent,
  );

  @override
  Widget build(BuildContext context) {
    final packagePauta = canCalculate ? _singlePackagePauta : null;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (subtitle != null && subtitle!.isNotEmpty) Text(subtitle!),
          if (packagePauta != null) ...[
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => CommercialPackageDoseScreen(
                    initialPauta: packagePauta,
                    canal: canal,
                  ),
                ),
              ),
              icon: const Icon(VetIcons.calculator),
              label: const Text('Calcular según el empaque'),
            ),
          ],
          if (_hasAgentPauta) ...[
            const SizedBox(height: 8),
            if (onOpenDrugCalculator != null)
              OutlinedButton.icon(
                onPressed: onOpenDrugCalculator,
                icon: const Icon(VetIcons.calculator),
                label: const Text('Calcular dosis en mg/kg'),
              )
            else
              const Text(
                'La dosis en mg/kg se calcula en la calculadora por agente '
                'farmacéutico con el catálogo verificado.',
              ),
          ],
          const SizedBox(height: 8),
          if (canCalculate && mostrarPautasSinRevisar(canal))
            for (final pauta in pautas.where(
              (p) => puedeAbrirPautaParaRevision(
                p,
                canCalculate: canCalculate,
                canal: canal,
              ),
            ))
              OutlinedButton.icon(
                onPressed: () => _openPauta(context, pauta),
                icon: const Icon(VetIcons.calculator),
                label: Text('Calcular pauta específica · ${pauta.species}'),
              ),
          ManufacturerPautaSection(pautas: pautas),
        ],
      ),
    );
  }
}
