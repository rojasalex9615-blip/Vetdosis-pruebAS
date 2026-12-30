import '../../../core/widgets/action_pastels.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/clinical_panel.dart';
import '../../../core/widgets/glass_surface.dart';
import '../../../core/widgets/neu_header_card.dart';
import '../../../core/widgets/neu_identity.dart';
import '../../../core/widgets/calculator_surface.dart';
import '../../patients/domain/patient_repository.dart';
import '../../core/presentation/core_view_model.dart';
import 'fluid_therapy_panel.dart';
import '../../incubation/presentation/incubation_screen.dart';
import '../../aviculture/presentation/aviculture_screen.dart';
import '../../aviculture/presentation/broiler_screen.dart';
import '../../aviculture/presentation/poultry_index_screen.dart';
import 'package:flutter/material.dart';
import '../../doses/data/catalog_repository.dart';
import '../../doses/domain/quantity.dart';
import '../data/calculation_repository.dart';
import '../data/reference_library_repository.dart';
import 'reference_library_screen.dart';
import 'calculation_branch_menu.dart';
import '../../anesthesia/presentation/anesthesia_screen.dart';
import '../../doses/presentation/dose_screen.dart';
import '../domain/calculation_branch.dart';
import '../domain/calculation_catalog.dart';
import '../domain/calculation_engine.dart';
import 'calculation_view_model.dart';
import 'protocol_stages_screen.dart';
import '../../../vet_ui/vet_icons.dart';

/// Herramientas de la pantalla clínica. Las de producción y de exóticos ya no
/// viven aquí: tienen su propio apartado en Producción y en Exóticos.
const clinicalCalculationTools = <String>[
  'fluids',
  'cri',
  'adjustment',
  'protocols',
  'vitals',
  'withdrawals',
];

/// Calculadoras de producción (por cabeza, agua y alimento).
const productionCalculationTools = <String>['herd', 'water', 'feed'];

/// Calculadora de exóticos (peso metabólico).
const exoticCalculationTools = <String>['metabolic'];

/// Herramientas que no son fórmulas del catálogo sino pantallas propias.
const _extraToolTitles = <String, String>{
  'protocols': 'Protocolos por etapas',
  'vitals': 'Constantes fisiológicas',
  'metabolic': 'Peso metabólico en exóticos',
  'withdrawals': 'Tiempos de retiro',
};

String calculationToolTitle(String id, CalculationCatalog catalog) {
  for (final d in catalog.calculations) {
    if (d.id == id) return d.title;
  }
  return _extraToolTitles[id] ?? id;
}

class CalculationScreen extends StatefulWidget {
  const CalculationScreen({
    super.key,
    this.repository,
    this.doses,
    this.initialTool = 'fluids',
    this.showAviculture = false,
    this.tools = clinicalCalculationTools,
    this.title,
    this.branch = ClinicalBranch.small,
    this.startWithMenu = true,
    this.referenceLibrary,
    this.clinicId,
    this.patients,
    this.onFluidReminder,
  });
  final CalculationRepository? repository;
  final CatalogRepository? doses;
  final String initialTool;
  final bool showAviculture;

  /// Herramientas ofrecidas en el selector. La pantalla clínica no ofrece las
  /// de producción ni de exóticos: cada área tiene su propio apartado.
  final List<String> tools;

  /// Encabezado de la pantalla. Si es nulo se toma el título del catálogo de
  /// la herramienta activa.
  final String? title;

  /// Rama con la que abre el menu de calculadoras.
  final ClinicalBranch branch;

  /// Si abre en la lista de calculadoras o directo en [initialTool].
  final bool startWithMenu;
  final ReferenceLibraryRepository? referenceLibrary;
  final String? clinicId;
  final PatientRepository? patients;
  final void Function(String patientId, String summary)? onFluidReminder;
  @override
  State<CalculationScreen> createState() => _CalculationScreenState();
}

class _CalculationScreenState extends State<CalculationScreen> {
  late final CalculationViewModel model;
  final values = <String, String>{};
  String selected = 'fluids';
  String? referenceId;
  String referenceInput = '',
      referenceStep = '',
      breed = '',
      conditions = '',
      referenceOutput = '',
      referenceError = '';
  int generation = 0;
  bool reviewed = false, confirmed = false;

  /// Rama de trabajo del menu. Se queda local para no mover la rama del
  /// armazon (y con ella el Inicio) al abrir una calculadora.
  late ClinicalBranch branch = widget.branch;
  bool menu = true;
  @override
  void initState() {
    super.initState();
    selected = widget.initialTool;
    menu = widget.startWithMenu;
    model = CalculationViewModel(
      widget.repository ?? AssetCalculationRepository(),
      widget.doses ?? AssetCatalogRepository(),
    );
    model.load();
  }

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  void reset(String value) {
    setState(() {
      selected = value;
      referenceId = null;
      values.clear();
      referenceInput = '';
      referenceStep = '';
      referenceOutput = '';
      referenceError = '';
      reviewed = false;
      confirmed = false;
      generation++;
    });
    model.clear();
  }

  void referenceCalculate(ClinicalReference r) {
    setState(() {
      referenceOutput = '';
      referenceError = '';
      reviewed = false;
      confirmed = false;
    });
    try {
      if (!r.evidence.verified) {
        throw const FormatException('Referencia sin verificar.');
      }
      final weight = Quantity.parse(referenceInput);
      switch (r.type) {
        case 'constante':
          referenceOutput = r.evaluate(weight);
        case 'metabolico':
          referenceOutput =
              'Peso metabólico aproximado: ${r.metabolicWeight(weight).toStringAsPrecision(7)} kg^${r.data['exponente']}. No es una dosis ni un factor automático de escalamiento.';
        case 'protocolo':
          final results = r.protocol(
            model.doseCatalog!,
            weight,
            Quantity.parse(referenceStep),
            breed: breed,
            conditions: conditions
                .split(';')
                .where((s) => s.trim().isNotEmpty)
                .map((s) => s.trim())
                .toList(),
          );
          referenceOutput = results
              .map(
                (p) =>
                    '${p.stage} · ${p.drug} · ${p.presentation}: ${displayCalculation(p.result.mass)} mg · ${displayCalculation(p.result.volume)} ml · graduado ${displayCalculation(p.result.roundedVolume)} ml${p.result.alerts.isEmpty ? '' : '\nBLOQUEADO: ${p.result.alerts.join(' ')}'}',
              )
              .join('\n\n');
          if (results.any((p) => !p.result.canConfirm)) {
            referenceError =
                'Hay alertas: este protocolo no puede confirmarse.';
          }
        default:
          throw const FormatException('Referencia no calculable.');
      }
    } on FormatException catch (e) {
      referenceError = e.message;
    }
    setState(() {});
  }

  /// Si la herramienta de constantes puede mostrar las guardadas en la base.
  bool get showsStoredConstants =>
      selected == 'vitals' &&
      widget.referenceLibrary != null &&
      widget.clinicId != null;

  /// Abre la calculadora elegida en el menu. Las que tienen pantalla propia
  /// se empujan encima; las que son una formula se muestran aqui mismo.
  void openEntry(CalculationEntry entry) {
    final route = entry.route;
    if (route != null) {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(entry.title)),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _routeScreen(route),
            ),
          ),
        ),
      );
      return;
    }
    if (showsBranchMenu) {
      final tool = entry.tool;
      if (tool == null) return;
      Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Cálculos clínicos')),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: CalculationScreen(
                repository: widget.repository,
                doses: widget.doses,
                initialTool: tool,
                tools: [tool],
                title: entry.title,
                branch: branch,
                startWithMenu: false,
                referenceLibrary: widget.referenceLibrary,
                clinicId: widget.clinicId,
                patients: widget.patients,
                onFluidReminder: widget.onFluidReminder,
              ),
            ),
          ),
        ),
      );
      return;
    }
    setState(() => menu = false);
    reset(entry.tool ?? selected);
  }

  Widget _routeScreen(String route) => switch (route) {
    'Calculo rapido' => DoseScreen(repository: widget.doses),
    'Protocolos por etapas' => const ProtocolStagesScreen(),
    'Aves · Capacidad e instalaciones' => const AvicultureScreen(),
    'Aves · Incubacion' => const IncubationScreen(),
    'Aves · Engorda' => const BroilerScreen(),
    'Aves · Indices productivos' => const PoultryIndexScreen(),
    _ => const SizedBox.shrink(),
  };

  /// Entrada directa a la calculadora por agente farmacéutico desde la
  /// biblioteca, sin pasar por el menú de herramientas.
  void openDoseCalculator() {
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Dosis por agente farmacéutico')),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: DoseScreen(repository: widget.doses),
          ),
        ),
      ),
    );
  }

  /// El menu por rama es la entrada de «Calculos clinicos». Produccion y
  /// exoticos traen su propia lista de herramientas y abren directo en la
  /// suya, sin ofrecer las clinicas.
  bool get showsBranchMenu =>
      widget.startWithMenu && widget.tools == clinicalCalculationTools;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: model,
    builder: (context, _) {
      final catalog = model.catalog;
      if (catalog == null) {
        return model.error != null
            ? Text(model.error!)
            : const Center(child: CircularProgressIndicator());
      }
      // El menu por rama es la entrada de «Calculos clinicos».
      if (menu && showsBranchMenu) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.referenceLibrary != null && widget.clinicId != null)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final section in ['fisiologia', 'laboratorio'])
                    OutlinedButton.icon(
                      style: (section == 'fisiologia'
                          ? ActionPastel.mint
                          : ActionPastel.sky).inTheme(context),
                      icon: Icon(section == 'fisiologia'
                          ? VetIcons.heartPulse
                          : VetIcons.flask),
                      label: Text(section == 'fisiologia'
                          ? 'Constantes y fisiología'
                          : 'Referencias de laboratorio'),
                      onPressed: () => Navigator.push<void>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ReferenceLibraryScreen(
                            repository: widget.referenceLibrary!,
                            clinicId: widget.clinicId!,
                            initialSection: section,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            CalculationBranchMenu(
              branch: branch,
              showAviculture: widget.showAviculture,
              onBranchChanged: (value) => setState(() => branch = value),
              onOpen: openEntry,
              onOpenAnesthesia: () => Navigator.of(context).push<void>(
                MaterialPageRoute(builder: (_) => AnesthesiaScreen(
                  openTool: (workspace, id, species) {
                    if (id == 'fisiologia' || id == 'laboratorio') {
                      if (widget.referenceLibrary == null || widget.clinicId == null) {
                        ScaffoldMessenger.of(workspace).showSnackBar(const SnackBar(
                          content: Text('Catálogo no disponible en esta sesión')));
                        return;
                      }
                      Navigator.of(workspace).push<void>(MaterialPageRoute(
                        builder: (_) => ReferenceLibraryScreen(
                          repository: widget.referenceLibrary!, clinicId: widget.clinicId!,
                          initialSection: id, initialSearch: species),
                      ));
                      return;
                    }
                    Navigator.of(workspace).push<void>(MaterialPageRoute(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: Text(switch (id) {
                          'dose' => 'Dosis y volumen',
                          'cri' => 'Infusión continua (CRI)',
                          'fluids' => 'Fluidoterapia',
                          _ => 'Herramienta clínica',
                        })),
                        body: SingleChildScrollView(padding: const EdgeInsets.all(16),
                          child: id == 'dose' ? _routeScreen('Calculo rapido') : CalculationScreen(repository: widget.repository,
                            doses: widget.doses, initialTool: id, tools: [id],
                            startWithMenu: false, referenceLibrary: widget.referenceLibrary,
                            clinicId: widget.clinicId, patients: widget.patients,
                            onFluidReminder: widget.onFluidReminder)),
                      ),
                    ));
                  },
                )),
              ),
            ),
          ],
        );
      }
      final defs = catalog.calculations.where((d) => d.id == selected).toList();
      final def = defs.isEmpty ? null : defs.single;
      final type = switch (selected) {
        'vitals' => 'constante',
        'protocols' => 'protocolo',
        'withdrawals' => 'retiro',
        'metabolic' => 'metabolico',
        'adjustment' => 'ajuste',
        _ => '',
      };
      final refs = catalog.references.where((r) => r.type == type).toList();
      final chosen = refs.where((r) => r.id == referenceId).toList();
      final reference = chosen.isEmpty ? null : chosen.single;
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (showsBranchMenu)
                IconButton(
                  tooltip: 'Volver a las calculadoras',
                  icon: const Icon(VetIcons.chevronLeft),
                  onPressed: () => setState(() => menu = true),
                ),
              Expanded(
                child: CalculatorHeading(
                  id: selected,
                  title: widget.title ?? 'Cálculos clínicos',
                ),
              ),
            ],
          ),
          if (widget.showAviculture)
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const AvicultureScreen(),
                ),
              ),
              icon: const Icon(VetIcons.stable),
              label: const Text('Aves · Capacidad e instalaciones'),
            ),
          if (widget.showAviculture)
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const IncubationScreen(),
                ),
              ),
              icon: const Icon(VetIcons.egg),
              label: const Text('Aves · Incubación'),
            ),
          if (widget.showAviculture)
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const BroilerScreen()),
              ),
              icon: const Icon(VetIcons.bird),
              label: const Text('Aves · Engorda'),
            ),
          if (widget.showAviculture)
            OutlinedButton.icon(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => const PoultryIndexScreen(),
                ),
              ),
              icon: const Icon(VetIcons.chartGrowth),
              label: const Text('Aves · Índices productivos'),
            ),
          const SizedBox(height: 12),
          if (widget.referenceLibrary != null && widget.clinicId != null) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ReferenceLibraryScreen(
                        repository: widget.referenceLibrary!,
                        clinicId: widget.clinicId!,
                        canCalculate: true,
                        onOpenDrugCalculator: openDoseCalculator,
                      ),
                    ),
                  ),
                  icon: const Icon(VetIcons.heartPulse),
                  label: const Text('Referencias fisiológicas'),
                ),
                OutlinedButton.icon(
                  onPressed: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ReferenceLibraryScreen(
                        repository: widget.referenceLibrary!,
                        clinicId: widget.clinicId!,
                        initialSection: 'laboratorio',
                        canCalculate: true,
                        onOpenDrugCalculator: openDoseCalculator,
                      ),
                    ),
                  ),
                  icon: const Icon(VetIcons.flask),
                  label: const Text('Referencias de laboratorio'),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          const Text(
            'Los parámetros son indicados por el MVZ. La app no selecciona tratamientos. Los resultados no se guardan en el expediente ni emiten recetas automáticamente.',
          ),
          const SizedBox(height: 16),
          if (widget.tools.length > 1)
            CalculatorSelectorCard(
              id: selected,
              title: 'Herramienta',
              child: DropdownButtonFormField<String>(
                borderRadius: neuDropdownRadius(context),
                key: ValueKey('tool:$selected'),
                initialValue: selected,
                style: Theme.of(
                  context,
                ).textTheme.bodyMedium?.copyWith(fontSize: 14),
                isDense: false,
                itemHeight: null,
                isExpanded: true,
                decoration: InputDecoration(
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(),
                  enabledBorder: NeuInputBorder(
                    dark: Theme.of(context).brightness == Brightness.dark,
                    depth: 1.8,
                  ),
                  filled: true,
                ),
                items: [
                  for (final d in catalog.calculations)
                    if (widget.tools.contains(d.id))
                      DropdownMenuItem(
                        value: d.id,
                        child: Text(
                          d.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  for (final entry in _extraToolTitles.entries)
                    if (widget.tools.contains(entry.key))
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(
                          entry.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                ],
                onChanged: (v) {
                  if (v != null) reset(v);
                },
              ),
            ),
          const SizedBox(height: 16),
          if (type.isNotEmpty) ...[
            // Las constantes guardadas en la base se consultan aqui mismo.
            // El catalogo incluido en la app no trae ninguna, y antes esta
            // herramienta solo decia «sin referencias» aunque la clinica
            // tuviera cientos guardadas. Siguen pendientes de revision MVZ:
            // se muestran con su fuente, no evaluan un valor medido.
            if (showsStoredConstants)
              ReferenceLibraryPanel(
                key: ValueKey('stored-constants:${widget.clinicId}'),
                repository: widget.referenceLibrary!,
                clinicId: widget.clinicId!,
                showSections: false,
              ),
            if (refs.isEmpty && !showsStoredConstants)
              Text(
                selected == 'vitals'
                    ? 'Sin referencias disponibles en este momento. Las constantes guardadas se consultan con cuenta de clínica y conexión; sin ellas no se proponen valores.'
                    : 'Sin referencias disponibles. Faltan datos con fuente y estado de verificación; no se proponen valores.',
              ),
            if (refs.isNotEmpty)
              DropdownButtonFormField<String>(
                borderRadius: neuDropdownRadius(context),
                key: ValueKey('$selected:$generation'),
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText:
                      'Referencia exacta (especie / producto / condición)',
                ),
                items: [
                  for (final r in refs)
                    DropdownMenuItem(
                      value: r.id,
                      child: Text('${r.species} · ${r.title}'),
                    ),
                ],
                onChanged: (v) {
                  setState(() {
                    referenceId = v;
                    referenceInput = '';
                    referenceStep = '';
                    breed = '';
                    conditions = '';
                    referenceOutput = '';
                    referenceError = '';
                    reviewed = false;
                    confirmed = false;
                  });
                  model.clear();
                },
              ),
            if (reference != null) ...[
              Text(
                '${reference.evidence.verified ? 'Verificada' : 'Sin verificar'} · Fuente: ${reference.evidence.source ?? 'pendiente'}',
              ),
              if (selected == 'withdrawals')
                Text(
                  'Producto: ${reference.data['producto_id']} · ${reference.data['presentacion']}\nEspecie: ${reference.species} · Vía: ${reference.data['via']} · Destino: ${reference.data['destino']} · México\nRetiro: ${reference.evidence.verified && reference.data['tiempo'] != null ? '${reference.data['tiempo']} ${reference.data['unidad']}' : 'No disponible con referencia verificada'}',
                ),
              if (['protocols', 'vitals', 'metabolic'].contains(selected)) ...[
                TextFormField(
                  key: ValueKey('input:$referenceId'),
                  decoration: InputDecoration(
                    labelText: selected == 'vitals'
                        ? '${reference.data['parametro']} (${reference.data['unidad']})'
                        : 'Peso (kg)',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (v) {
                    setState(() {
                      referenceInput = v;
                      referenceOutput = '';
                      referenceError = '';
                      reviewed = false;
                      confirmed = false;
                    });
                    if (selected == 'vitals' &&
                        v.trim().isNotEmpty &&
                        reference.evidence.verified) {
                      referenceCalculate(reference);
                    }
                  },
                ),
                if (selected == 'protocols') ...[
                  TextFormField(
                    key: ValueKey('step:$referenceId'),
                    decoration: const InputDecoration(
                      labelText: 'Graduación de jeringa (ml)',
                    ),
                    onChanged: (v) {
                      setState(() {
                        referenceStep = v;
                        referenceOutput = '';
                        reviewed = false;
                        confirmed = false;
                      });
                    },
                  ),
                  TextFormField(
                    key: ValueKey('breed:$referenceId'),
                    decoration: const InputDecoration(labelText: 'Raza'),
                    onChanged: (v) {
                      setState(() {
                        breed = v;
                        referenceOutput = '';
                        reviewed = false;
                        confirmed = false;
                      });
                    },
                  ),
                  TextFormField(
                    key: ValueKey('conditions:$referenceId'),
                    decoration: const InputDecoration(
                      labelText: 'Condiciones (separadas por ;)',
                    ),
                    onChanged: (v) {
                      setState(() {
                        conditions = v;
                        referenceOutput = '';
                        reviewed = false;
                        confirmed = false;
                      });
                    },
                  ),
                  const Text(
                    'No se verifica automáticamente compatibilidad entre fármacos. Revisa todas las etapas antes de confirmar.',
                  ),
                ],
                CalculatorActionButton(
                  id: selected,
                  onPressed: reference.evidence.verified
                      ? () => referenceCalculate(reference)
                      : null,
                  child: const Text('Evaluar referencia'),
                ),
              ],
            ],
          ],
          if (selected == 'fluids')
            FluidTherapyPanel(
              patients: widget.patients,
              clinicId: widget.clinicId,
              references: widget.referenceLibrary,
              onReminder: widget.onFluidReminder,
            ),
          if (def != null &&
              selected != 'fluids' &&
              (selected != 'adjustment' || reference != null)) ...[
            NeuHeaderCard(
              title: 'Datos del cálculo',
              icon: calculatorIdentity(selected).icon,
              color: calculatorIdentity(selected).color,
              soft: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final f in def.inputs)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: CalculatorFieldLabel(
                          label: f.label,
                          child: TextFormField(
                            key: ValueKey(
                              '$selected:$generation:${f.id}:$referenceId',
                            ),
                            initialValue: f.id == 'factor'
                                ? reference?.data['factor'] as String?
                                : null,
                            readOnly: f.id == 'factor',
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: InputDecoration(
                              helperMaxLines: 4,
                              helperText: [
                                ?calculatorUnitHint(f.label),
                                if (f.zero)
                                  'Permite 0 si el MVZ así lo indica.',
                              ].join('\n'),
                            ),
                            onChanged: (v) {
                              values[f.id] = v;
                              model.clear();
                              setState(() {
                                reviewed = false;
                                confirmed = false;
                              });
                            },
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            CalculatorActionButton(
              id: selected,
              onPressed: () {
                if (reference?.data['factor'] != null) {
                  values['factor'] = reference!.data['factor'] as String;
                }
                setState(() {
                  reviewed = false;
                  confirmed = false;
                });
                model.calculate(def, values, adjustment: reference);
              },
              child: const Text('Calcular con parámetros capturados'),
            ),
            if (model.result != null) ...[
              const SizedBox(height: 16),
              ClinicalPanel(
                'Resultado matemático · sin redondeo para administración',
                Icons.calculate_outlined,
                accent: useDarkNeuGlass(context)
                    ? calculatorIdentity(selected).color
                    : null,
                children: [
                  for (final entry in model.result!.values.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Text(
                        '${def.outputs[entry.key] ?? entry.key}: ${displayCalculation(entry.value)}',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                    ),
                  const Divider(height: 20),
                  for (final note in model.result!.notes)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(note),
                    ),
                  const Text(
                    'Visualización aproximada a 9 decimales. No redondear a gotas ni graduación de jeringa sin revisar el equipo y la dosis entregada.',
                  ),
                ],
              ),
            ],
          ],
          if (model.error != null)
            Text(
              model.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (referenceOutput.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                referenceOutput,
                style: TextStyle(
                  color:
                      referenceOutput.contains('Por debajo') ||
                          referenceOutput.contains('Por encima')
                      ? Theme.of(context).colorScheme.error
                      : null,
                ),
              ),
            ),
          if (referenceError.isNotEmpty)
            Text(
              referenceError,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (model.result != null ||
              (selected == 'protocols' &&
                  referenceOutput.isNotEmpty &&
                  referenceError.isEmpty)) ...[
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: reviewed,
              title: const Text(
                'Revisé especie, unidades, presentación, parámetros y fuentes aplicables.',
              ),
              onChanged: (v) => setState(() {
                reviewed = v ?? false;
                confirmed = false;
              }),
            ),
            OutlinedButton(
              onPressed: reviewed && !confirmed
                  ? () => setState(() => confirmed = true)
                  : null,
              child: Text(
                confirmed
                    ? 'Revisión confirmada; no constituye receta'
                    : 'Confirmar revisión del cálculo',
              ),
            ),
          ],
        ],
      );
      // Fluidotherapy already owns a surface for standalone use.
      return selected == 'fluids'
          ? content
          : CalculatorSurface(id: selected, child: content);
    },
  );
}
