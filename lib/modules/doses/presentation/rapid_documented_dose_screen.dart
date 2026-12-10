import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';

import '../domain/dosis_farmacologica.dart';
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
    this.embedded = false,
  });

  final FarmacologicoCatalog catalog;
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

  @override
  void dispose() {
    weight.dispose();
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Quantity? kg;
    try {
      kg = Quantity.parse(weight.text.trim().replaceAll(',', '.'));
    } on FormatException {
      kg = null;
    }
    final result = pauta == null || kg == null
        ? null
        : calcularDosisFarmacologica(pauta: pauta!, peso: kg);
    final matches = species == null || query.trim().isEmpty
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
        const Text(
          'Consulta rápida de una pauta documentada. Elige la indicación publicada y comprueba el peso antes de usar el resultado.',
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: species,
          decoration: const InputDecoration(labelText: 'Especie'),
          items: [
            for (final value in widget.catalog.especies)
              DropdownMenuItem(value: value, child: Text(value)),
          ],
          onChanged: (value) => setState(() {
            species = value;
            drug = null;
            pauta = null;
            query = '';
            search.clear();
          }),
        ),
        const SizedBox(height: 12),
        if (species != null) ...[
          TextField(
            controller: search,
            decoration: const InputDecoration(
              labelText: 'Buscar principio activo',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (value) => setState(() {
              query = value;
              drug = null;
              pauta = null;
            }),
          ),
          if (query.trim().isNotEmpty && matches.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'No hay pautas documentadas para esta búsqueda y especie.',
              ),
            ),
          for (final item in drug == null ? matches : const <PrincipioActivo>[])
            ListTile(
              title: Text(item.nombre),
              onTap: () => setState(() {
                drug = item;
                pauta = null;
                query = item.nombre;
                search.text = item.nombre;
              }),
            ),
        ],
        if (drug != null) ...[
          const SizedBox(height: 12),
          Text(
            'Indicación documentada',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          RadioGroup<String>(
            groupValue: pauta?.id,
            onChanged: (id) => setState(() {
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
                    subtitle: Text(option.dosisTexto),
                    value: option.id,
                  ),
              ],
            ),
          ),
        ],
        if (pauta != null) ...[
          const SizedBox(height: 12),
          Text(
            'Fuente: ${pauta!.cita}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: weight,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Peso en kg'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          if (!pauta!.calculable)
            Text(pauta!.motivoCalculoNoDisponible!)
          else if (result != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result.texto,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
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
                      VetNotice(
                        text: 'Advertencias: $caution',
                        icon: VetIcons.alertOctagon,
                        kind: VetBadgeKind.warning,
                      ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.copy_outlined),
                      label: const Text('Copiar cálculo'),
                      onPressed: () async {
                        final text = [
                          'Consulta de dosis · requiere revisión clínica',
                          'Especie: $species',
                          'Principio activo: ${drug!.nombre}',
                          'Peso: ${weight.text.trim()} kg',
                          'Resultado aritmético: ${result.texto}',
                          'Pauta original: ${pauta!.dosisTexto}',
                          'Indicación: ${pauta!.indicacion}',
                          if (pauta!.via case final via? when via.isNotEmpty)
                            'Vía: $via',
                          if (pauta!.intervalo case final intervalo?
                              when intervalo.isNotEmpty)
                            'Frecuencia: $intervalo',
                          if (pauta!.contraindicaciones case final caution?
                              when caution.isNotEmpty)
                            'Advertencias: $caution',
                          'Fuente: ${pauta!.cita}',
                        ].join('\n');
                        await Clipboard.setData(ClipboardData(text: text));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Cálculo copiado con su fuente y advertencias.',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}
