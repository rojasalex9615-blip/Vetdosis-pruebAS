import 'package:flutter/material.dart';

import '../../catalog_sync/data/catalog_sync_factory.dart';
import '../../catalog_sync/data/catalog_sync_repository.dart';
import '../domain/catalog.dart';
import '../domain/commercial_package_dose.dart';
import '../domain/manufacturer_pauta.dart';
import '../domain/pauta_dose_plan.dart';
import '../domain/pauta_review_gate.dart';
import '../domain/quantity.dart';
import '../domain/vademecum_catalog.dart';
import 'commercial_package_dose_screen.dart' show unvalidatedPautaNotice;

/// Arithmetic for an explicitly selected manufacturer label. This is a
/// consultation only: it does not prescribe, round or convert units.
class RapidCommercialDose extends StatefulWidget {
  const RapidCommercialDose({
    super.key,
    this.userId,
    this.clinicId,
    this.offline = false,
    this.channel = const String.fromEnvironment('APP_CHANNEL'),
    this.weightController,
    this.allowManualWeight = false,
    this.validateWeight,
    this.weightIdentity,
    this.requiredSpecies,
    this.catalogSync,
    this.bundled,
    this.canReadValidatedCatalog = true,
  });

  final String? userId, clinicId, requiredSpecies;
  final String channel;
  final bool offline, canReadValidatedCatalog, allowManualWeight;
  final TextEditingController? weightController;
  final Future<bool> Function()? validateWeight;
  final Object? weightIdentity;
  final CatalogSyncRepository? catalogSync;
  final ManufacturerPautaCatalog? bundled;

  @override
  State<RapidCommercialDose> createState() => _RapidCommercialDoseState();
}

class _RapidCommercialDoseState extends State<RapidCommercialDose> {
  final _query = TextEditingController();
  final _manualWeight = TextEditingController();
  List<ManufacturerPauta>? _entries;
  ManufacturerPauta? _selected;
  String? _species, _loadNotice, _error;
  PautaDoseResult? _result;
  bool _checked = false, _checking = false;
  int _loadGeneration = 0, _inputGeneration = 0;
  TextEditingController get _weight => widget.weightController ?? _manualWeight;

  @override
  void initState() {
    super.initState();
    _weight.addListener(_weightChanged);
    _load();
  }

  @override
  void didUpdateWidget(covariant RapidCommercialDose oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.weightController != widget.weightController) {
      (oldWidget.weightController ?? _manualWeight).removeListener(
        _weightChanged,
      );
      _weight.addListener(_weightChanged);
      _invalidate();
    }
    if (oldWidget.weightIdentity != widget.weightIdentity) _invalidate();
    if (oldWidget.requiredSpecies != widget.requiredSpecies) {
      _species = null;
      _selected = null;
      _query.clear();
      _invalidate();
    }
    if (oldWidget.userId != widget.userId ||
        oldWidget.clinicId != widget.clinicId ||
        oldWidget.channel != widget.channel ||
        oldWidget.offline != widget.offline ||
        oldWidget.catalogSync != widget.catalogSync ||
        oldWidget.bundled != widget.bundled ||
        oldWidget.canReadValidatedCatalog != widget.canReadValidatedCatalog) {
      _selected = null;
      _species = null;
      _query.clear();
      _manualWeight.clear();
      _entries = null;
      _loadNotice = null;
      _invalidate();
      _load();
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _inputGeneration++;
    _weight.removeListener(_weightChanged);
    _manualWeight.dispose();
    _query.dispose();
    super.dispose();
  }

  void _invalidate({bool resetReview = true}) {
    _inputGeneration++;
    _checking = false;
    if (resetReview) _checked = false;
    _result = null;
    _error = null;
  }

  void _weightChanged() {
    if (mounted) setState(_invalidate);
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final user = widget.userId;
    final clinic = widget.clinicId;
    final channel = widget.channel;
    final offline = widget.offline;
    final authorized = widget.canReadValidatedCatalog;
    final bundled = widget.bundled;
    final repository = widget.catalogSync;
    bool current() => mounted && generation == _loadGeneration;
    try {
      final pending = bundled ?? await ManufacturerPautaCatalog.load();
      if (!current()) return;
      List<ManufacturerPauta> entries = pending.pautas;
      String? notice;
      if (user != null && clinic != null && authorized) {
        try {
          final sync =
              repository ??
              await createCatalogSyncRepository(
                userId: user,
                clinicId: clinic,
                channel: channel,
                offline: offline,
              );
          if (!current()) return;
          final catalog = await VademecumCatalogLoader(
            sync: sync,
            pendingLoader: () async => pending,
          ).load(clinicId: clinic, authorized: true, allowRemote: !offline);
          if (!current()) return;
          entries = catalog.entries;
          if (catalog.remoteError) {
            notice = 'No se pudo confirmar la actualización del catálogo.';
          }
        } catch (_) {
          notice = 'No se pudo confirmar la actualización del catálogo.';
        }
      }
      if (!current()) return;
      setState(() {
        _entries = pautasVisibles(entries, canal: channel);
        _loadNotice = notice;
      });
    } catch (_) {
      if (!current()) return;
      setState(() {
        _entries = const [];
        _loadNotice = 'No se pudo cargar el catálogo del fabricante.';
      });
    }
  }

  /// Avoid making a search category equivalent to a patient's exact species.
  /// Only simple, explicitly declared species terms are accepted for a saved
  /// weight. A label with qualifiers or multiple species stays consultable by
  /// manually confirming the applicable variant and entering a manual weight.
  String? _simpleSpecies(String name) {
    final key = normalizeDoseSearch(name).trim();
    return switch (key) {
      'perro' || 'perros' || 'canino' || 'caninos' => 'Caninos',
      'gato' || 'gatos' || 'felino' || 'felinos' => 'Felinos',
      'bovino' || 'bovinos' => 'Bovinos',
      'cerdo' || 'cerdos' || 'porcino' || 'porcinos' => 'Porcinos',
      'ovino' || 'ovinos' => 'Ovinos',
      'caprino' || 'caprinos' => 'Caprinos',
      'caballo' || 'caballos' || 'equino' || 'equinos' => 'Equinos',
      'conejo' || 'conejos' => 'Conejos',
      _ => null,
    };
  }

  PautaDosePlan? _plan(ManufacturerPauta pauta) {
    if (!mostrarPautasSinRevisar(widget.channel) ||
        (widget.weightIdentity != null && !pauta.isValidated) ||
        !pauta.canCalculate ||
        pauta.calculator != PautaCalculator.package ||
        pauta.presentation.trim().isEmpty ||
        const {
          '-',
          '--',
          'no especificado',
          'no especificada',
          'sin datos',
          'no aplica',
          'pendiente',
        }.contains(normalizeDoseSearch(pauta.presentation).trim()) ||
        commercialPackageUnitFrom(pauta.doseUnit) == null ||
        pauta.literal.trim().isEmpty) {
      return null;
    }
    if (widget.requiredSpecies case final patient?) {
      final group = _simpleSpecies(patient);
      if (group == null || group != _simpleSpecies(pauta.species)) return null;
    }
    try {
      final plan = PautaDosePlan.from(pauta, canal: widget.channel);
      if (plan.kind != PautaDoseKind.proportional ||
          !plan.canCalculate ||
          plan.ratio?.perKg.positive != true) {
        return null;
      }
      return plan;
    } on FormatException {
      return null;
    }
  }

  Future<void> _calculate() async {
    if (!_checked || _checking || _selected == null) return;
    final plan = _plan(_selected!);
    if (plan == null) return;
    final input = _weight.text.trim();
    final ticket = ++_inputGeneration;
    setState(() {
      _result = null;
      _error = null;
      _checking = true;
    });
    try {
      final kg = Quantity.parse(input);
      if (!kg.positive) {
        throw const FormatException('Indica un peso mayor que cero.');
      }
      final validate = widget.validateWeight;
      if ((widget.requiredSpecies != null && validate == null) ||
          (validate != null && !await validate())) {
        throw const FormatException(
          'No se pudo confirmar el peso. Selecciónalo de nuevo o captúralo manualmente.',
        );
      }
      if (!mounted ||
          ticket != _inputGeneration ||
          input != _weight.text.trim()) {
        return;
      }
      final result = plan.calculate(weightKg: kg);
      setState(() => _result = result);
    } on FormatException catch (e) {
      if (mounted && ticket == _inputGeneration) {
        setState(() => _error = e.message.toString());
      }
    } catch (_) {
      if (mounted && ticket == _inputGeneration) {
        setState(() => _error = 'No se pudo confirmar el cálculo comercial.');
      }
    } finally {
      if (mounted && ticket == _inputGeneration) {
        setState(() => _checking = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _entries;
    if (rows == null) return const LinearProgressIndicator();
    final query = normalizeDoseSearch(_query.text).trim();
    final selected = _selected;
    final required = widget.requiredSpecies;
    final patientGroup = required == null ? null : _simpleSpecies(required);
    final group = required == null ? _species : patientGroup;
    final matches = group == null || query.isEmpty
        ? const <ManufacturerPauta>[]
        : rows
              .where(
                (p) =>
                    p.productName.isNotEmpty &&
                    pautaDeEspecie(p, group) &&
                    normalizeDoseSearch(
                      '${p.productName} ${p.manufacturer}',
                    ).contains(query),
              )
              .take(31)
              .toList();
    final plan = selected == null ? null : _plan(selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Pauta comercial del fabricante'),
        if (_loadNotice case final notice?) Text(notice),
        if (required != null)
          Text(
            patientGroup == null
                ? 'La especie del paciente no se puede confirmar para el cálculo comercial.'
                : 'Especie del paciente: $required',
          )
        else
          DropdownButtonFormField<String>(
            initialValue: _species,
            key: ValueKey((_loadGeneration, required)),
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Especie comercial'),
            items: [
              for (final species in especiesDelVademecum)
                DropdownMenuItem(value: species, child: Text(species)),
            ],
            onChanged: (species) => setState(() {
              _species = species;
              _selected = null;
              _query.clear();
              _invalidate();
            }),
          ),
        if (group != null) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _query,
            decoration: const InputDecoration(
              labelText: 'Buscar marca o fabricante',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (_) => setState(() {
              _selected = null;
              _invalidate();
            }),
          ),
          if (selected == null && query.isNotEmpty && matches.isEmpty)
            const Text('Sin pautas para esa marca y especie.'),
          if (selected == null && matches.length > 30)
            const Text('Acota la búsqueda para ver otras variantes.'),
          if (selected == null)
            for (final p in matches.take(30))
              ListTile(
                title: Text(p.productName),
                subtitle: Text(
                  [
                    p.manufacturer,
                    p.species,
                    p.presentation.isEmpty
                        ? 'Presentación no indicada'
                        : p.presentation,
                    if (p.indication.isNotEmpty) p.indication,
                    if (p.literal.isNotEmpty) p.literal,
                  ].where((value) => value.isNotEmpty).join(' · '),
                ),
                onTap: () => setState(() {
                  _selected = p;
                  _invalidate();
                }),
              ),
        ],
        if (selected != null) ...[
          const SizedBox(height: 12),
          Text(
            selected.productName,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text('Especie de etiqueta: ${selected.species}'),
          Text(
            'Presentación: ${selected.presentation.isEmpty ? 'No indicada' : selected.presentation}',
          ),
          Text('Pauta de etiqueta: ${selected.literal}'),
          if (selected.indication.isNotEmpty)
            Text('Indicación: ${selected.indication}'),
          if (selected.route.isNotEmpty) Text('Vía: ${selected.route}'),
          if (selected.interval.isNotEmpty)
            Text('Frecuencia: ${selected.interval}'),
          if (selected.duration.isNotEmpty)
            Text('Duración: ${selected.duration}'),
          if (selected.ageWeightLimits.isNotEmpty)
            Text('Límites de edad o peso: ${selected.ageWeightLimits}'),
          if (selected.applications.isNotEmpty)
            Text('Aplicaciones: ${selected.applications}'),
          if (selected.repeatConditions.isNotEmpty)
            Text('Repetición: ${selected.repeatConditions}'),
          if (selected.siteMax.isNotEmpty)
            Text('Máximo por sitio: ${selected.siteMax}'),
          if (selected.contraindications.isNotEmpty)
            Text('Precauciones: ${selected.contraindications}'),
          if (selected.withdrawal.isNotEmpty)
            Text('Retiro: ${selected.withdrawal}'),
          Text(
            'Fuente: ${selected.evidenceUrl.isEmpty ? selected.productUrl : selected.evidenceUrl}',
          ),
          if (!selected.isValidated) const Text(unvalidatedPautaNotice),
          TextButton(
            onPressed: () => setState(() {
              _selected = null;
              _invalidate();
            }),
            child: const Text('Cambiar variante comercial'),
          ),
          if (plan == null)
            const Text(
              'Solo consulta: la rápida requiere especie compatible, presentación, unidad de empaque y una regla proporcional sin ambigüedades. Revisa la ficha completa.',
            )
          else ...[
            if (widget.weightController == null || widget.allowManualWeight)
              TextField(
                controller: _weight,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Peso comercial (kg)',
                ),
              )
            else if (_weight.text.trim().isNotEmpty)
              Text('Peso usado: ${_weight.text.trim()} kg'),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Revisé especie, presentación y pauta de la etiqueta.',
              ),
              value: _checked,
              onChanged: _checking
                  ? null
                  : (value) => setState(() {
                      _invalidate(resetReview: false);
                      _checked = value ?? false;
                    }),
            ),
            FilledButton(
              onPressed:
                  _checked && !_checking && _weight.text.trim().isNotEmpty
                  ? _calculate
                  : null,
              child: const Text('Calcular pauta comercial'),
            ),
            if (_checking) const LinearProgressIndicator(),
          ],
          if (_error case final e?) Text(e),
          if (_result case final result?) ...[
            Text(
              'Resultado aritmético: ${result.value}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(result.detail),
            const Text('No es una receta ni autoriza redondear o fraccionar.'),
          ],
        ],
      ],
    );
  }
}
