import 'package:flutter/material.dart';

import '../data/reference_library_repository.dart';

/// Documentary-only browser. Never feeds calculators or patient records.
class ConsolidatedReferenceScreen extends StatefulWidget {
  const ConsolidatedReferenceScreen({
    super.key,
    required this.repository,
    required this.clinicId,
    this.initialSection = 'products',
    this.initialSearch = '',
    this.parentKey,
  });

  final ConsolidatedReferenceRepository repository;
  final String clinicId;
  final String initialSection;
  final String initialSearch;
  final String? parentKey;

  @override
  State<ConsolidatedReferenceScreen> createState() =>
      _ConsolidatedReferenceScreenState();
}

class _ConsolidatedReferenceScreenState
    extends State<ConsolidatedReferenceScreen> {
  static const sections = {
    'products': 'Productos comerciales',
    'ingredients': 'Principios activos',
    'regimens': 'Pautas',
    'physiology': 'Constantes y fisiología',
    'laboratory': 'Laboratorio',
  };
  static const labels = {
    'manufacturer': 'Fabricante',
    'registration': 'Registro literal',
    'jurisdiction': 'Jurisdicción',
    'ingredients': 'Ingredientes',
    'concentration': 'Concentración',
    'presentation': 'Presentación',
    'form': 'Forma',
    'species': 'Especie',
    'synonyms': 'Sinónimos',
    'kind': 'Tipo de pauta',
    'indication': 'Indicación',
    'route': 'Vía',
    'dose': 'Dosis documental',
    'interval': 'Intervalo',
    'duration': 'Duración',
    'structured_original': 'Valores originales (no calculables)',
    'domain': 'Grupo de referencia',
    'taxon': 'Taxón según fuente',
    'parameter': 'Parámetro',
    'min': 'Mínimo literal',
    'max': 'Máximo literal',
    'unit': 'Unidad original',
    'literal': 'Valor literal',
    'conditions': 'Condiciones y notas',
    'source_url': 'URL de fuente',
    'provenance': 'Procedencia',
  };
  late String section = widget.initialSection;
  late final search = TextEditingController(text: widget.initialSearch);
  List<Map<String, dynamic>> items = [];
  int total = 0;
  int generation = 0;
  bool busy = false;
  bool failed = false;
  String appliedQuery = '';

  @override
  void initState() {
    super.initState();
    load(reset: true);
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load({required bool reset}) async {
    if (busy && !reset) return;
    final request = ++generation;
    final offset = reset ? 0 : items.length;
    if (reset) appliedQuery = search.text.trim();
    final query = appliedQuery;
    setState(() {
      busy = true;
      failed = false;
      if (reset) {
        items = [];
        total = 0;
      }
    });
    try {
      final page = await widget.repository.listConsolidated(
        widget.clinicId, section, query, offset,
        parentKey: widget.parentKey,
      );
      if (!mounted || generation != request) return;
      setState(() {
        items = [...items, ...page.items];
        total = page.total;
      });
    } catch (_) {
      if (mounted && generation == request) setState(() => failed = true);
    } finally {
      if (mounted && generation == request) setState(() => busy = false);
    }
  }

  String display(Object? value) {
    if (value == null) return '';
    if (value is Map) {
      return value.entries
          .where((entry) => entry.value != null && entry.value.toString().isNotEmpty)
          .map((entry) => '${entry.key}: ${display(entry.value)}')
          .join(' · ');
    }
    return value.toString();
  }

  Widget referenceCard(Map<String, dynamic> row) {
    final detail = Map<String, dynamic>.from(row['detail'] as Map? ?? {});
    final key = row['source_key']?.toString() ?? '';
    return Card(
      child: ExpansionTile(
        title: Text(display(row['title'])),
        subtitle: Text('${display(row['source'])} · No revisado / no validado'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in labels.entries)
            if (display(detail[entry.key]).isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: SelectableText('${entry.value}: ${display(detail[entry.key])}'),
              ),
          if ((section == 'products' || section == 'ingredients') && key.isNotEmpty)
            OutlinedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ConsolidatedReferenceScreen(
                    repository: widget.repository,
                    clinicId: widget.clinicId,
                    initialSection: 'regimens',
                    parentKey: key,
                  ),
                ),
              ),
              child: const Text('Consultar pautas relacionadas'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Catálogo documental beta')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('No revisado / no validado. Solo consulta documental. '
            'No calcula dosis, asigna pacientes ni interpreta resultados.'),
        const SizedBox(height: 12),
        if (widget.parentKey == null)
          DropdownButtonFormField<String>(
            initialValue: section,
            decoration: const InputDecoration(labelText: 'Sección'),
            items: [
              for (final entry in sections.entries)
                DropdownMenuItem(value: entry.key, child: Text(entry.value)),
            ],
            onChanged: (value) {
              if (value == null || value == section) return;
              setState(() => section = value);
              load(reset: true);
            },
          )
        else
          const Text('Pautas relacionadas por identificador de origen'),
        const SizedBox(height: 12),
        TextField(
          controller: search,
          maxLength: 80,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => load(reset: true),
          decoration: InputDecoration(
            labelText: 'Buscar en catálogo',
            suffixIcon: IconButton(
              tooltip: 'Buscar',
              onPressed: () => load(reset: true),
              icon: const Icon(Icons.search),
            ),
          ),
        ),
        if (busy) const LinearProgressIndicator(),
        if (failed) ...[
          const Text('Consulta no disponible. Revisa conexión y permisos de la beta.'),
          TextButton(onPressed: () => load(reset: true), child: const Text('Reintentar')),
        ],
        if (!busy && !failed) Text('$total registros documentales'),
        if (!busy && !failed && items.isEmpty)
          const Text('No hay resultados vinculados o coincidentes.'),
        for (final row in items) referenceCard(row),
        if (items.length < total)
          OutlinedButton(
            onPressed: busy ? null : () => load(reset: false),
            child: const Text('Ver más'),
          ),
      ],
    ),
  );
}
