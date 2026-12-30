import '../../../core/widgets/action_pastels.dart';
import '../../../vet_ui/vet_theme.dart';
import 'dose_metric.dart';
import '../../../core/widgets/glass_surface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';

import '../domain/dosis_farmacologica.dart';
import '../domain/dose_record.dart' show volumenDeEmpaque;
import '../domain/pauta_farmacologica.dart';
import '../domain/quantity.dart';

class RapidDocumentedDoseLoader extends StatefulWidget {
  const RapidDocumentedDoseLoader({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<RapidDocumentedDoseLoader> createState() =>
      _RapidDocumentedDoseLoaderState();
}

class _RapidDocumentedDoseLoaderState extends State<RapidDocumentedDoseLoader> {
  late final future = FarmacologicoCatalog.load();

  @override
  Widget build(BuildContext context) => FutureBuilder<FarmacologicoCatalog>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Center(
          child: Text('No se pudo cargar el catálogo de dosis.'),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      return RapidDocumentedDoseScreen(
        catalog: snapshot.data!,
        embedded: widget.embedded,
      );
    },
  );
}

/// Consulta breve de una pauta publicada. No elige una indicación ni una dosis
/// por el clínico, y no convierte una pauta bibliográfica en pauta de marca.
class RapidDocumentedDoseScreen extends StatefulWidget {
  const RapidDocumentedDoseScreen({
    super.key,
    required this.catalog,
    this.initialPauta,
    this.initialSpecies,
    this.embedded = false,
  });

  final FarmacologicoCatalog catalog;
  final PautaFarmacologica? initialPauta;
  final String? initialSpecies;
  final bool embedded;

  @override
  State<RapidDocumentedDoseScreen> createState() =>
      _RapidDocumentedDoseScreenState();
}

class _RapidDocumentedDoseScreenState extends State<RapidDocumentedDoseScreen> {
  String? species;
  String query = '';
  PrincipioActivo? drug;
  PautaFarmacologica? pauta;
  final weight = TextEditingController();
  final search = TextEditingController();
  final concentration = TextEditingController();
  bool convert = false;

  @override
  void initState() {
    super.initState();
    final selected = widget.initialPauta;
    if (selected == null || !widget.catalog.pautas.contains(selected)) return;
    drug = widget.catalog.porId[selected.idFarmaco];
    if (drug == null) return;
    pauta = selected;
    species = selected.especies.contains(widget.initialSpecies)
        ? widget.initialSpecies
        : selected.especies.length == 1
        ? selected.especies.single
        : null;
  }

  void clearVolume() {
    concentration.clear();
    convert = false;
  }

  void choose(PrincipioActivo item, [PautaFarmacologica? selected]) =>
      setState(() {
        drug = item;
        pauta = selected;
        query = item.nombre;
        search.text = item.nombre;
        clearVolume();
      });

  void changeQuery(String value) => setState(() {
    clearVolume();
    query = value;
    drug = null;
    pauta = null;
  });

  // Los atajos solo incluyen principios con alguna pauta calculable.
  Iterable<PrincipioActivo> get suggestions {
    final ids = {
      for (final row in widget.catalog.pautas)
        if (row.especies.contains(species) && row.calculable) row.idFarmaco,
    };
    return widget.catalog.principios
        .where((item) => ids.contains(item.id))
        .take(6);
  }

  Widget quickChoice(PrincipioActivo item) {
    final rows = widget.catalog.pautasDe(item.id, especie: species);
    final single = rows.length == 1 && rows.single.calculable
        ? rows.single
        : null;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: const VetIconBox(icon: VetIcons.pills, size: 32),
      trailing: const Icon(VetIcons.chevronRight, size: 18),
      title: Text(
        single == null
            ? item.nombre
            : [
                item.nombre,
                if (single.indicacion.isNotEmpty) single.indicacion,
                single.dosisTexto,
              ].join(' · '),
      ),
      onTap: () => choose(item, single),
    );
  }

  Quantity? positive(String text) {
    try {
      final value = Quantity.parse(text);
      return value.positive ? value : null;
    } on FormatException {
      return null;
    }
  }

  @override
  void dispose() {
    concentration.dispose();
    weight.dispose();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locked = widget.initialPauta != null && pauta != null;
    final kg = positive(weight.text);
    final strength = positive(concentration.text);
    final result = pauta == null || kg == null || species == null
        ? null
        : calcularDosisFarmacologica(pauta: pauta!, peso: kg);
    final converted = convert && result?.unidad == 'mg' && strength != null
        ? volumenDeEmpaque(
            dosisMg: result!.minimas,
            dosisMaximaMg: result.maximas,
            concentracionMgMl: strength,
          )
        : null;
    final tooSmall = converted?.minimo.display() == '0';
    final volume = tooSmall ? null : converted;
    final matches = species == null || drug != null || query.trim().isEmpty
        ? const <PrincipioActivo>[]
        : widget.catalog.buscar(query, especie: species).take(15).toList();
    final options = drug == null
        ? const <PautaFarmacologica>[]
        : widget.catalog.pautasDe(drug!.id, especie: species);

    return ListView(
      shrinkWrap: widget.embedded,
      physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.all(16),
      children: [
        GlassSurface(
          child: Row(
            children: [
              Icon(
                VetIcons.calculator,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  locked
                      ? 'Confirma la especie, la pauta y el peso.'
                      : 'Elige especie y fármaco. Confirma la indicación y el peso.',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: species,
          isExpanded: true,
          borderRadius: BorderRadius.circular(20),
          decoration: const InputDecoration(
            labelText: 'Especie',
            prefixIcon: Icon(VetIcons.paw),
          ),
          items: [
            for (final value
                in locked ? pauta!.especies.toSet() : widget.catalog.especies)
              DropdownMenuItem(value: value, child: Text(value)),
          ],
          onChanged: (value) => setState(() {
            species = value;
            weight.clear();
            clearVolume();
            if (locked) return;
            drug = null;
            pauta = null;
            query = '';
            search.clear();
          }),
        ),
        const SizedBox(height: 12),
        if (locked)
          VetCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  drug!.nombre,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(pauta!.indicacion),
                Text(pauta!.dosisTexto),
              ],
            ),
          )
        else if (species != null) ...[
          TextField(
            controller: search,
            decoration: InputDecoration(
              labelText: 'Buscar principio activo',
              prefixIcon: const Icon(VetIcons.search),
              suffixIcon: query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Cambiar fármaco',
                      icon: const Icon(VetIcons.close),
                      onPressed: () {
                        search.clear();
                        changeQuery('');
                      },
                    ),
            ),
            onChanged: changeQuery,
          ),
          if (query.trim().isEmpty)
            Column(
              children: [for (final item in suggestions) quickChoice(item)],
            ),
          if (drug == null && query.trim().isNotEmpty && matches.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No hay pautas documentadas para esta búsqueda y especie.',
              ),
            ),
          for (final item in matches)
            ListTile(
              leading: const VetIconBox(icon: VetIcons.pills, size: 34),
              title: Text(item.nombre),
              onTap: () => choose(item),
            ),
        ],
        if (drug != null && !locked) ...[
          const SizedBox(height: 12),
          Text(
            'Indicación documentada',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          RadioGroup<String>(
            groupValue: pauta?.id,
            onChanged: (id) => setState(() {
              clearVolume();
              for (final option in options) {
                if (option.id == id) pauta = option;
              }
            }),
            child: Column(
              children: [
                for (final option in options)
                  RadioListTile<String>(
                    title: Text(
                      option.indicacion.isEmpty
                          ? 'Sin indicación publicada'
                          : option.indicacion,
                    ),
                    subtitle: Text(
                      [
                        option.dosisTexto,
                        if (option.via case final via?
                            when via.isNotEmpty && via != '--')
                          via,
                        if (option.intervalo case final intervalo?
                            when intervalo.isNotEmpty && intervalo != '--')
                          intervalo,
                        if (!option.calculable) 'Solo consulta',
                      ].join(' · '),
                    ),
                    value: option.id,
                  ),
              ],
            ),
          ),
        ],
        if (pauta != null && species != null) ...[
          const SizedBox(height: 12),
          Text(
            'Fuente: ${pauta!.citaVisible}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (pauta!.calculable)
            TextField(
              controller: weight,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Peso en kg',
                prefixIcon: const Icon(VetIcons.scale),
                errorMaxLines: 4,
                errorText: weight.text.isNotEmpty && kg == null
                    ? 'Ingresa un peso positivo en kg.'
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
          const SizedBox(height: 12),
          if (!pauta!.calculable)
            Text(pauta!.motivoCalculoNoDisponible!)
          else if (result?.minimas.display() == '0')
            const Text(
              'La dosis es menor que la precisión disponible. Revisa el peso.',
            )
          else if (result != null)
            VetCard(
              accent: VetColors.brandSky,
              glassPanel: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DoseMetric(
                    label: 'Dosis calculada',
                    value: result.texto,
                    icon: VetIcons.calculator,
                    highlight: true,
                  ),
                  const SizedBox(height: 12),
                  Text('Pauta original: ${pauta!.dosisTexto}'),
                  if (pauta!.via case final via?
                      when via.isNotEmpty && via != '--')
                    Text('Vía: $via'),
                  if (pauta!.intervalo case final intervalo?
                      when intervalo.isNotEmpty && intervalo != '--')
                    Text('Frecuencia: $intervalo'),
                  if (pauta!.duracion case final duracion?
                      when duracion.isNotEmpty && duracion != '--')
                    Text('Duración: $duracion'),
                  Text(
                    'Indicación: ${pauta!.indicacion.isEmpty ? 'No especificada' : pauta!.indicacion}',
                  ),
                  if (pauta!.contraindicaciones case final caution?
                      when caution.isNotEmpty && caution != '--')
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: VetNotice(
                        text: 'Advertencias: $caution',
                        icon: VetIcons.alertOctagon,
                        kind: VetBadgeKind.warning,
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (result.unidad == 'mg') ...[
                    FilterChip(
                      label: const Text('Calcular también en mL'),
                      selected: convert,
                      onSelected: (value) => setState(() {
                        convert = value;
                        concentration.clear();
                      }),
                    ),
                    if (convert) const SizedBox(height: 12),
                    if (convert)
                      TextField(
                        controller: concentration,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Concentración del envase (mg/mL)',
                          errorMaxLines: 4,
                          errorText:
                              concentration.text.isNotEmpty && strength == null
                              ? 'Ingresa una concentración positiva.'
                              : null,
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                    if (tooSmall)
                      const Text(
                        'El volumen es menor que la precisión disponible. Revisa la concentración.',
                      ),
                    if (volume != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: DoseMetric(
                          label: 'Volumen calculado',
                          value: volume.texto,
                          icon: Icons.water_drop_outlined,
                          highlight: true,
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                  OutlinedButton.icon(
                    style: ActionPastel.lilac.inTheme(context),
                    icon: const Icon(Icons.copy_outlined),
                    label: const Text('Copiar cálculo'),
                    onPressed: convert && volume == null
                        ? null
                        : () async {
                            final text = [
                              'Consulta de dosis · requiere revisión clínica',
                              'Especie: $species',
                              'Principio activo: ${drug!.nombre}',
                              'Peso: ${weight.text.trim()} kg',
                              'Resultado aritmético: ${result.texto}',
                              if (volume != null)
                                'Volumen: ${volume.texto} · ${concentration.text.trim()} mg/mL',
                              'Pauta original: ${pauta!.dosisTexto}',
                              'Indicación: ${pauta!.indicacion}',
                              if (pauta!.via case final via?
                                  when via.isNotEmpty)
                                'Vía: $via',
                              if (pauta!.intervalo case final intervalo?
                                  when intervalo.isNotEmpty)
                                'Frecuencia: $intervalo',
                              if (pauta!.duracion case final duracion?
                                  when duracion.isNotEmpty && duracion != '--')
                                'Duración: $duracion',
                              if (pauta!.contraindicaciones case final caution?
                                  when caution.isNotEmpty && caution != '--')
                                'Advertencias: $caution',
                              'Fuente: ${pauta!.citaVisible}',
                            ].join('\n');
                            await Clipboard.setData(ClipboardData(text: text));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Cálculo copiado para revisión clínica.',
                                  ),
                                ),
                              );
                            }
                          },
                  ),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
