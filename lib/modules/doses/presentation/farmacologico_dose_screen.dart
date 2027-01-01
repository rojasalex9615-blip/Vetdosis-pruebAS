import '../../../vet_ui/record_typography.dart';
import '../../../vet_ui/vet_theme.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/clinical_panel.dart';
import '../../../core/widgets/species_icons.dart';
import '../domain/dose_species.dart';
import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../vet_ui/vet_icons.dart';
import '../../patients/domain/recorded_weight.dart';
import '../data/local_dose_record_store.dart';
import '../domain/catalog.dart';
import '../domain/dose_record.dart';
import '../domain/dosis_farmacologica.dart';
import '../domain/manufacturer_pauta.dart';
import '../domain/pauta_farmacologica.dart';
import '../domain/peso_del_expediente.dart';
import '../domain/quantity.dart';
import 'farmacologico_views.dart' show GrupoChip;

/// Abre la calculadora cargando antes el activo.
///
/// Sirve para los accesos que no tienen el catálogo en la mano. Mientras lee el
/// archivo muestra el aviso; si falla, lo dice en vez de abrir en blanco.
class FarmacologicoDoseLoader extends StatefulWidget {
  const FarmacologicoDoseLoader({
    super.key,
    this.embedded = false,
    this.recordedWeight,
    this.pesoDelExpediente,
    this.onChoosePatient,
    this.validateRecordedWeight,
  });

  final bool embedded;
  final RecordedPatientWeight? recordedWeight;
  final PesoDelExpediente? pesoDelExpediente;
  final Future<void> Function()? onChoosePatient;

  /// Revalida que el peso medido siga vigente antes de calcular con él.
  final Future<bool> Function(RecordedPatientWeight)? validateRecordedWeight;

  @override
  State<FarmacologicoDoseLoader> createState() =>
      _FarmacologicoDoseLoaderState();
}

class _FarmacologicoDoseLoaderState extends State<FarmacologicoDoseLoader> {
  late final catalogFuture = FarmacologicoCatalog.load();
  @override
  Widget build(BuildContext context) => FutureBuilder<FarmacologicoCatalog>(
    future: catalogFuture,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'No se pudo cargar el vademécum de dosis. Vuelve a abrir '
            'la calculadora para intentarlo otra vez.',
          ),
        );
      }
      final catalog = snapshot.data;
      if (catalog == null) {
        // Texto y no rueda: una animación infinita impide que las pruebas de
        // pantalla se asienten mientras el activo grande se lee en su isolate.
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Text('Cargando el vademécum de dosis…'),
        );
      }
      return FarmacologicoDoseScreen(
        catalog: catalog,
        embedded: widget.embedded,
        simple: true,
        recordedWeight: widget.recordedWeight,
        pesoDelExpediente: widget.pesoDelExpediente,
        onChoosePatient: widget.onChoosePatient,
        validateRecordedWeight: widget.validateRecordedWeight,
      );
    },
  );
}

/// Calculadora por principio activo.
///
/// El orden es obligatorio: especie, principio, pauta y peso. La especie va
/// primero porque la misma dosis no vale para un perro y para un bovino, y la
/// pauta la elige el médico veterinario: la app no escoge por él.
class FarmacologicoDoseScreen extends StatefulWidget {
  const FarmacologicoDoseScreen({
    super.key,
    required this.catalog,
    this.marcas = const [],
    this.recordedWeight,
    this.pesoDelExpediente,
    this.onChoosePatient,
    this.validateRecordedWeight,
    this.embedded = false,
    this.simple = false,
    this.records,
    this.actorId,
    this.patient,
    this.patientSpecies,
  });

  final FarmacologicoCatalog catalog;
  final bool embedded;
  final bool simple;

  /// Pautas comerciales: solo para ofrecer la concentración del empaque cuando
  /// el dato es inequívoco. No aportan dosis.
  final List<ManufacturerPauta> marcas;

  /// Peso medido y guardado del paciente. Si viene, no se escribe a mano.
  final RecordedPatientWeight? recordedWeight;

  /// Peso que ya está anotado en el expediente. Se ofrece escrito, con su
  /// fecha a la vista, y el cálculo queda ligado a ese paciente.
  final PesoDelExpediente? pesoDelExpediente;

  final Future<void> Function()? onChoosePatient;

  /// Revalida que el peso medido siga vigente antes de calcular con él.
  final Future<bool> Function(RecordedPatientWeight)? validateRecordedWeight;

  /// Destino de los cálculos. Sin almacén no se ofrece guardar.
  final DoseRecordStore? records;

  final String? actorId, patientSpecies;
  final ({String clinicId, String patientId, String patientName})? patient;

  @override
  State<FarmacologicoDoseScreen> createState() =>
      _FarmacologicoDoseScreenState();
}

class _FarmacologicoDoseScreenState extends State<FarmacologicoDoseScreen> {
  final _busqueda = TextEditingController();
  final _peso = TextEditingController();
  final _concentracion = TextEditingController();
  String? _especie;

  PrincipioActivo? _principio;
  PautaFarmacologica? _pauta;
  Quantity? _graduacion;
  DoseRecord? _guardado, _pendingSave;
  String? _guardandoError;
  bool _guardando = false;
  DoseRecordStore? get _registros => widget.records;
  bool? _pesoVigente;
  bool _showVolumeConversion = false;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _actualizarPaciente();
  }

  @override
  void didUpdateWidget(covariant FarmacologicoDoseScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final anterior = oldWidget.recordedWeight;
    final actual = widget.recordedWeight;
    if ((anterior == null
            ? actual != null
            : actual == null || !anterior.sameMeasurement(actual)) ||
        oldWidget.patient != widget.patient ||
        oldWidget.patientSpecies != widget.patientSpecies ||
        oldWidget.pesoDelExpediente != widget.pesoDelExpediente ||
        oldWidget.catalog != widget.catalog) {
      _actualizarPaciente();
    } else if (actual != null &&
        oldWidget.validateRecordedWeight != widget.validateRecordedWeight) {
      _validarMedicion(actual);
    }
  }

  void _actualizarPaciente() {
    _revision++;
    _especie = null;
    _busqueda.clear();
    _reiniciarSeleccion();
    _pendingSave = null;
    final peso = widget.recordedWeight;
    _peso.text = peso?.kg ?? widget.pesoDelExpediente?.kg ?? '';
    _pesoVigente = true;
    if (peso != null) _validarMedicion(peso);
  }

  void _validarMedicion(RecordedPatientWeight peso) {
    final revisar = widget.validateRecordedWeight;
    _pesoVigente = revisar == null ? false : null;
    final revision = ++_revision;
    if (revisar != null) _revisarPeso(peso, revisar, revision);
  }

  Future<void> _revisarPeso(
    RecordedPatientWeight peso,
    Future<bool> Function(RecordedPatientWeight) revisar,
    int revision,
  ) async {
    var vigente = false;
    try {
      vigente = await revisar(peso);
    } catch (_) {
      vigente = false;
    }
    if (mounted && revision == _revision) {
      setState(() => _pesoVigente = vigente);
    }
  }

  @override
  void dispose() {
    _busqueda.dispose();
    _peso.dispose();
    _concentracion.dispose();
    super.dispose();
  }

  void _reiniciarSeleccion({
    PrincipioActivo? principio,
    PautaFarmacologica? pauta,
  }) {
    _principio = principio;
    _pauta = pauta;
    _showVolumeConversion = false;
    _graduacion = null;
    _concentracion.clear();
    _guardado = null;
    _guardandoError = null;
  }

  void _elegirEspecie(String? especie) => setState(() {
    if (_especie == especie) return;
    _especie = especie;
    if (widget.recordedWeight == null && widget.pesoDelExpediente == null) {
      _peso.clear();
    }
    _busqueda.clear();
    _reiniciarSeleccion();
  });

  void _elegirPrincipio(PrincipioActivo principio) => setState(() {
    _busqueda.text = principio.nombre;
    _reiniciarSeleccion(principio: principio);
  });

  void _elegirPauta(PautaFarmacologica pauta) => setState(() {
    if (_pauta != pauta) {
      _reiniciarSeleccion(principio: _principio, pauta: pauta);
    }
  });

  String? get _clinica =>
      widget.recordedWeight?.clinicId ??
      widget.pesoDelExpediente?.clinicId ??
      widget.patient?.clinicId;

  String get _pacienteId =>
      widget.recordedWeight?.patientId ??
      widget.pesoDelExpediente?.patientId ??
      widget.patient?.patientId ??
      '';

  String? get _pacienteNombre =>
      widget.recordedWeight?.patientName ??
      widget.pesoDelExpediente?.patientName ??
      widget.patient?.patientName;

  Quantity? _cantidad(TextEditingController controller) {
    final texto = controller.text.trim();
    if (texto.isEmpty) return null;
    try {
      final cantidad = Quantity.parse(texto);
      return cantidad.positive ? cantidad : null;
    } on FormatException {
      return null;
    }
  }

  Quantity? get _pesoValido => _cantidad(_peso);

  Quantity? get _concentracionValida => _cantidad(_concentracion);

  /// Concentraciones que el empaque declara para este principio, cuando el dato
  /// no deja duda: un solo principio y masa por mililitro.
  List<(String, String)> get _presets {
    final principio = _principio;
    if (principio == null) return const [];
    final nombre = normalizeDoseSearch(principio.nombre);
    final vistos = <String>{};
    final salida = <(String, String)>[];
    for (final marca in widget.marcas) {
      if (nombre.isEmpty || normalizeDoseSearch(marca.ingredients) != nombre) {
        continue;
      }
      final base = marca.ingredientBase.toLowerCase().replaceAll(' ', '');
      final unit = marca.ingredientUnit.trim().toLowerCase();
      final factor = switch ((unit, base)) {
        ('mg', 'porml') => '1',
        ('g', 'por100ml') => '10',
        _ => null,
      };
      if (factor == null) continue;
      final String texto;
      try {
        final mgMl =
            Quantity.parse(marca.ingredientAmount) * Quantity.parse(factor);
        if (!mgMl.positive) continue;
        texto = mgMl.display(places: 9);
        if (Quantity.parse(texto).compareTo(mgMl) != 0) continue;
      } on FormatException {
        continue;
      }
      final clave = '$texto|${marca.productName}';
      if (!vistos.add(clave)) continue;
      salida.add(('${marca.productName} · ${marca.presentation}', texto));
    }
    return salida.take(6).toList();
  }

  DoseRecord _registro(DosisCalculada dosis, VolumenDeEmpaque? volumen) {
    final ahora = DateTime.now().toUtc();
    final pauta = _pauta!;
    return DoseRecord(
      id: nuevoDoseRecordId(),
      createdAt: ahora,
      principio: _principio!.nombre,
      pautaId: pauta.id,
      indicacion: pauta.indicacion,
      especie: _especie!,
      catalogVersion: widget.catalog.version,
      sourceSnapshot: pauta.source,
      via: pauta.via ?? '',
      intervalo: pauta.intervalo ?? '',
      dosisLiteral: pauta.dosisTexto,
      cita: pauta.cita,
      pesoKg: _peso.text.trim(),
      resultadoMg: dosis.texto,
      concentracionMgMl: volumen?.concentracion.display(places: 9),
      resultadoMl: volumen?.texto,
      clinicId: _clinica,
      patientId: _pacienteId.isEmpty ? null : _pacienteId,
      patientName: _pacienteNombre,
      actorId: widget.actorId,
    );
  }

  Future<void> _guardar(DosisCalculada dosis, VolumenDeEmpaque? volumen) async {
    final revision = _revision;
    final store = _registros;
    if (store == null || _guardando || _guardado != null) return;
    setState(() {
      _guardando = true;
      _guardandoError = null;
    });
    try {
      if (widget.recordedWeight case final weight?) {
        if (!await (widget.validateRecordedWeight?.call(weight) ??
            Future.value(false))) {
          if (mounted && revision == _revision) {
            setState(() => _pesoVigente = false);
          }
          throw StateError('La medición ya no está vigente.');
        }
      }
      if (!mounted || revision != _revision) return;
      final candidate = _registro(dosis, volumen);
      String signature(DoseRecord value) => jsonEncode(
        value.toJson()
          ..remove('id')
          ..remove('created_at'),
      );
      if (_pendingSave == null ||
          signature(candidate) != signature(_pendingSave!)) {
        _pendingSave = candidate;
      }
      final guardado = await store.save(_pendingSave!);
      if (!mounted || revision != _revision) return;
      setState(() => _guardado = guardado);
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(
          () => _guardandoError =
              'No se confirmó el guardado. Revisa la conexión, permisos y vigencia de la fuente; puedes reintentar.',
        );
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact =
        MediaQuery.sizeOf(context).width < 400 ||
        MediaQuery.textScalerOf(context).scale(16) > 20;
    final availableSpecies = widget.catalog.especies
        .where(
          (s) =>
              widget.patientSpecies == null ||
              doseSpeciesKey(s) == doseSpeciesKey(widget.patientSpecies!),
        )
        .toList();
    final pautas = _principio == null
        ? const <PautaFarmacologica>[]
        : widget.catalog.pautasDe(_principio!.id, especie: _especie);
    final principios = _especie == null || _principio != null
        ? const <PrincipioActivo>[]
        : widget.catalog.buscar(_busqueda.text, especie: _especie);
    final peso = _pesoVigente == true ? _pesoValido : null;
    final dosis = _pauta == null || peso == null
        ? null
        : calcularDosisFarmacologica(pauta: _pauta!, peso: peso);
    final concentracion = _concentracionValida;
    final volumen =
        dosis == null || !(_pauta?.porMasa ?? false) || concentracion == null
        ? null
        : volumenDeEmpaque(
            dosisMg: dosis.minimas,
            dosisMaximaMg: dosis.maximas,
            concentracionMgMl: concentracion,
          );

    return AbsorbPointer(
      absorbing: _guardando,
      child: ListView(
        shrinkWrap: widget.embedded,
        physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.patient != null &&
              widget.recordedWeight == null &&
              widget.pesoDelExpediente == null) ...[
            Text(
              'Paciente: ${widget.patient!.patientName}',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            const Text(
              'Escribe el peso usado para este cálculo. Guardarlo no registra una medición, receta ni aplicación.',
            ),
            const SizedBox(height: 12),
          ],
          if (_pesoVigente == null)
            const Text('Comprobando el peso registrado…')
          else if (_pesoVigente == false) ...[
            const VetNotice(
              kind: VetBadgeKind.warning,
              icon: VetIcons.warningTriangle,
              text:
                  'El peso registrado ya no está vigente o cambió. Elige el '
                  'paciente otra vez antes de calcular.',
            ),
            const SizedBox(height: 12),
          ] else if (widget.recordedWeight != null)
            _PacienteCard(widget.recordedWeight!)
          else if (widget.pesoDelExpediente case final expediente?) ...[
            ClinicalRecordCard(
              accent: VetColors.brandSky,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      expediente.patientName,
                      style: theme.textTheme.titleMedium,
                    ),
                    Text(expediente.detalle),
                    Text(
                      'Revisa que sea el peso de hoy; si no, mide y registra el '
                      'peso en el expediente antes de calcular.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ] else if (widget.onChoosePatient != null) ...[
            const Text(
              'Sin peso registrado, la dosis se calcula con un peso escrito a '
              'mano y el cálculo no queda ligado a ningún paciente.',
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: widget.onChoosePatient,
              icon: const Icon(VetIcons.userSearch),
              label: const Text('Elegir paciente y peso registrado'),
            ),
            const SizedBox(height: 12),
          ],
          DropdownButtonFormField<String>(
            key: ValueKey(_especie),
            initialValue: _especie,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Especie'),
            items: [
              for (final especie in availableSpecies)
                DropdownMenuItem(value: especie, child: Text(especie)),
            ],
            onChanged: availableSpecies.isEmpty ? null : _elegirEspecie,
          ),
          const SizedBox(height: 12),
          if (availableSpecies.isEmpty)
            const Text(
              'No hay pautas para la especie registrada de este paciente. Revisa su ficha; no se usarán las de otra especie.',
            )
          else if (_especie == null)
            const Text(
              'Elige la especie. Las pautas cambian con el paciente, así que '
              'no se muestran dosis hasta saber de qué especie se trata.',
            )
          else if (widget.simple && _principio != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_principio!.nombre),
              subtitle: const Text('Principio activo'),
              trailing: TextButton(
                onPressed: () => setState(() {
                  _busqueda.clear();
                  _reiniciarSeleccion();
                }),
                child: const Text('Cambiar'),
              ),
            )
          else ...[
            TextField(
              controller: _busqueda,
              decoration: InputDecoration(
                labelText: 'Buscar principio activo',
                prefixIcon: const Icon(VetIcons.search),
                suffixIcon: _busqueda.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Cambiar principio activo',
                        icon: const Icon(VetIcons.close),
                        onPressed: () => setState(() {
                          _busqueda.clear();
                          _reiniciarSeleccion();
                        }),
                      ),
              ),
              onChanged: (_) => setState(() => _reiniciarSeleccion()),
            ),
            const SizedBox(height: 4),
            SpeciesIcons(species: [_especie!]),
            if (_principio == null)
              Text(
                principios.isEmpty
                    ? 'Sin coincidencias para esta especie.'
                    : '${principios.length} principios con pauta en $_especie',
              ),
            for (final principio in principios.take(25))
              ListTile(
                dense: true,
                leading: const Icon(VetIcons.pills),
                title: Text(principio.nombre),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${widget.catalog.pautasDe(principio.id, especie: _especie).length} '
                      'pauta(s)',
                    ),
                    if (compact && principio.grupo != null)
                      GrupoChip(grupo: principio.grupo!),
                  ],
                ),
                trailing: compact || principio.grupo == null
                    ? null
                    : GrupoChip(grupo: principio.grupo!),
                selected: _principio?.id == principio.id,
                onTap: () => _elegirPrincipio(principio),
              ),
            if (principios.length > 25)
              Text('Escribe para acotar: hay ${principios.length}.'),
          ],
          if (_principio != null && (!widget.simple || _pauta == null)) ...[
            const Divider(),
            Text(
              'Pautas de ${_principio!.nombre} en $_especie',
              style: theme.textTheme.titleMedium,
            ),
            const Text('Elige la indicación. La app no elige por ti.'),
            if (pautas.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Este principio no tiene pauta para esa especie.'),
              ),
            for (final pauta in pautas)
              ClinicalRecordCard(
                highlighted: _pauta?.id == pauta.id,
                accent: _pauta?.id == pauta.id ? VetColors.turquoise : null,
                child: ListTile(
                  title: Text(
                    pauta.indicacion.isEmpty
                        ? 'Sin indicación'
                        : pauta.indicacion,
                    style: context.recordTitle,
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(
                        [
                          pauta.dosisTexto,
                          if (pauta.via case final via?
                              when via.isNotEmpty && via != '--')
                            via,
                          if (pauta.intervalo case final intervalo?
                              when intervalo.isNotEmpty && intervalo != '--')
                            intervalo,
                        ].join(' · '),
                        style: context.recordValue,
                      ),
                      const SizedBox(height: 4),
                      Text(pauta.citaVisible, style: context.recordNote),
                    ],
                  ),
                  isThreeLine: true,
                  trailing: _pauta?.id == pauta.id
                      ? const Icon(Icons.check_circle)
                      : null,
                  onTap: () => _elegirPauta(pauta),
                ),
              ),
          ],
          if (_pauta != null) ...[
            if (widget.simple)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _pauta!.indicacion.isEmpty
                      ? 'Sin indicación'
                      : _pauta!.indicacion,
                ),
                subtitle: Text('${_pauta!.dosisTexto}\n${_pauta!.citaVisible}'),
                trailing: TextButton(
                  onPressed: () => setState(() {
                    _reiniciarSeleccion(principio: _principio);
                  }),
                  child: const Text('Cambiar pauta'),
                ),
              ),
            const Divider(),
            Text('Peso del paciente', style: theme.textTheme.titleMedium),
            const SizedBox(height: 16),
            TextField(
              controller: _peso,
              readOnly: widget.recordedWeight != null,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Peso en kg',
                errorText: _peso.text.isNotEmpty && _pesoValido == null
                    ? 'Ingresa un peso positivo en kg.'
                    : null,
                helperText: widget.recordedWeight == null
                    ? null
                    : 'Peso medido y registrado; no se escribe aquí',
              ),
              onChanged: (_) => setState(() => _guardado = null),
            ),
            if (!_pauta!.calculable)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_pauta!.motivoCalculoNoDisponible!),
              )
            else if (dosis?.minimas.display() == '0')
              const Text(
                'La dosis es menor que la precisión disponible. Revisa el peso.',
              )
            else if (peso != null) ...[
              const SizedBox(height: 12),
              Text(
                _pauta!.porMasa ? 'Dosis en masa' : 'Dosis en volumen',
                style: theme.textTheme.titleMedium,
              ),
              ClinicalRecordCard(
                accent: VetColors.turquoise,
                highlighted: true,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dosis!.texto,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                      if (_pauta!.intervalo != null &&
                          _pauta!.intervalo!.isNotEmpty &&
                          _pauta!.intervalo != '--')
                        Text('Frecuencia: ${_pauta!.intervalo}'),
                      if (_pauta!.via != null &&
                          _pauta!.via!.isNotEmpty &&
                          _pauta!.via != '--')
                        Text('Vía: ${_pauta!.via}'),
                      const SizedBox(height: 8),
                      Text(
                        'Desde ${_pauta!.dosisTexto} × ${_peso.text.trim()} kg',
                      ),
                      if (_pauta!.contraindicaciones case final aviso?
                          when aviso.isNotEmpty && aviso != '--')
                        Text(
                          'Advertencias: $aviso',
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      Text(
                        _pauta!.citaVisible,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              if (_pauta!.porMasa && widget.simple) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() {
                      _showVolumeConversion = !_showVolumeConversion;
                      if (!_showVolumeConversion) {
                        _concentracion.clear();
                        _graduacion = null;
                        _guardado = null;
                      }
                    }),
                    child: Text(
                      _showVolumeConversion
                          ? 'Ocultar conversión'
                          : 'Convertir a mL (opcional)',
                    ),
                  ),
                ),
              ],
              if (_pauta!.porMasa &&
                  (!widget.simple || _showVolumeConversion)) ...[
                const SizedBox(height: 16),
                Text(
                  'Concentración del empaque',
                  style: theme.textTheme.titleMedium,
                ),
                const Text(
                  'Para obtener mL, escribe la concentración indicada en el envase. Si solo necesitas mg, deja el campo vacío.',
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _concentracion,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Concentración en mg/mL',
                    errorText:
                        _concentracion.text.isNotEmpty && concentracion == null
                        ? 'Ingresa una concentración positiva.'
                        : null,
                  ),
                  onChanged: (_) => setState(() => _guardado = null),
                ),
                if (_presets.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Declaradas por el fabricante (toca para usar):',
                    style: theme.textTheme.bodySmall,
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final (etiqueta, valor) in _presets)
                        ActionChip(
                          label: Text('$etiqueta · $valor mg/mL'),
                          onPressed: () => setState(() {
                            _concentracion.text = valor;
                            _guardado = null;
                          }),
                        ),
                    ],
                  ),
                ],
                if (volumen?.minimo.display() == '0')
                  const Text(
                    'El volumen es menor que la precisión disponible. Revisa la concentración.',
                  )
                else if (volumen != null) ...[
                  const SizedBox(height: 12),
                  ClinicalRecordCard(
                    accent: VetColors.lilac,
                    highlighted: true,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Volumen calculado',
                            style: theme.textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            volumen.texto,
                            style: theme.textTheme.headlineMedium,
                          ),
                          Text(
                            '${dosis.texto} ÷ ${volumen.concentracion.display(places: 9)} mg/mL',
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            children: [
                              for (final paso in const ['0,01', '0,1', '1'])
                                ChoiceChip(
                                  label: Text('Jeringa $paso mL'),
                                  selected:
                                      _graduacion != null &&
                                      _graduacion!.compareTo(
                                            Quantity.parse(paso),
                                          ) ==
                                          0,
                                  onSelected: (_) => setState(
                                    () => _graduacion = Quantity.parse(paso),
                                  ),
                                ),
                            ],
                          ),
                          if (volumen.redondeado(_graduacion) case final texto?)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                texto,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 16),
              if (_registros != null)
                CalculatorSaveButton(
                  enabled:
                      !_guardando &&
                      _guardado == null &&
                      (_concentracion.text.isEmpty || concentracion != null) &&
                      volumen?.minimo.display() != '0',
                  onPressed: () => _guardar(dosis, volumen),
                  paciente: _pacienteNombre,
                  guardando: _guardando,
                ),
              if (_guardado != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cálculo guardado: ${_guardado!.resumen}',
                        style: theme.textTheme.bodyMedium,
                      ),
                      Text(
                        _guardado!.syncedAt != null
                            ? 'Guardado en el expediente compartido, con su fuente.'
                            : 'Guardado en el destino configurado. No se confirmó '
                                  'una copia compartida.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              if (_guardandoError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _guardandoError!,
                    style: TextStyle(color: theme.colorScheme.error),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

class _PacienteCard extends StatelessWidget {
  const _PacienteCard(this.peso);

  final RecordedPatientWeight peso;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClinicalRecordCard(
      accent: VetColors.brandSky,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(peso.patientName, style: theme.textTheme.titleMedium),
            Text(
              'Peso medido: ${peso.kg} kg · '
              '${peso.observedAt.toLocal().toString().split('.').first}',
            ),
            Text(
              'Midió: ${peso.performedBy} · Registró: ${peso.recordedBy}',
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// Botón de guardado, con el nombre del paciente cuando lo hay.
class CalculatorSaveButton extends StatelessWidget {
  const CalculatorSaveButton({
    super.key,
    required this.enabled,
    required this.onPressed,
    required this.guardando,
    this.paciente,
  });

  final bool enabled, guardando;
  final VoidCallback onPressed;
  final String? paciente;

  @override
  Widget build(BuildContext context) {
    final destino = paciente == null
        ? 'el dispositivo'
        : 'la ficha de $paciente';
    return FilledButton.icon(
      onPressed: enabled ? onPressed : null,
      icon: guardando
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.save_outlined),
      label: Text(guardando ? 'Guardando…' : 'Guardar en $destino'),
    );
  }
}
