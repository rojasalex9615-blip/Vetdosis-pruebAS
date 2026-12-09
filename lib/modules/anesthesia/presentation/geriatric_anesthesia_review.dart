import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/geriatric_anesthesia_catalog.dart';

class GeriatricAnesthesiaReview extends StatefulWidget {
  const GeriatricAnesthesiaReview({super.key, this.catalog});

  final GeriatricAnesthesiaCatalog? catalog;

  @override
  State<GeriatricAnesthesiaReview> createState() =>
      _GeriatricAnesthesiaReviewState();
}

class _GeriatricAnesthesiaReviewState extends State<GeriatricAnesthesiaReview> {
  late Future<GeriatricAnesthesiaCatalog> catalogFuture;
  String category = 'Alertas';
  String species = 'Todas';
  String phase = 'Todas';
  String source = 'Todas';
  String status = 'Todos';
  String query = '';

  @override
  void initState() {
    super.initState();
    catalogFuture = widget.catalog == null
        ? GeriatricAnesthesiaCatalog.load()
        : Future.value(widget.catalog!);
  }

  void retry() {
    setState(() => catalogFuture = GeriatricAnesthesiaCatalog.load());
  }

  @override
  Widget build(BuildContext context) {
    final catalog = widget.catalog;
    if (catalog != null) return _buildCatalog(context, catalog);
    return FutureBuilder<GeriatricAnesthesiaCatalog>(
      future: catalogFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('No se pudo cargar el catálogo de revisión geriátrica.'),
              TextButton(onPressed: retry, child: const Text('Reintentar')),
            ],
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return _buildCatalog(context, snapshot.data!);
      },
    );
  }

  Widget _buildCatalog(BuildContext context, GeriatricAnesthesiaCatalog catalog) {
    final allEntries = [
      for (final section in catalog.sections) ...section.entries,
      ...catalog.additionalReferences,
    ];
    final categories = ['Todas', ...catalog.sections.map((section) => section.name),
      if (catalog.additionalReferences.isNotEmpty) 'Referencias complementarias'];
    final speciesOptions = _options(allEntries, (entry) => entry.species);
    final phaseOptions = _options(allEntries, (entry) => entry.phase);
    final sourceOptions = _options(allEntries, (entry) => entry.source);
    final statusOptions = _options(allEntries, (entry) => entry.status);
    final visible = allEntries.where((entry) {
      if (category != 'Todas' && entry.section != category) return false;
      if (species != 'Todas' &&
          !entry.species.toLowerCase().contains(species.toLowerCase())) {
        return false;
      }
      if (phase != 'Todas' && entry.phase != phase) return false;
      if (source != 'Todas' && entry.source != source) return false;
      if (status != 'Todos' && entry.status != status) return false;
      if (query.isNotEmpty &&
          !entry.values.values.any(
            (value) => value.toLowerCase().contains(query.toLowerCase()),
          )) {
        return false;
      }
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.errorContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            'Material documental no validado · uso de revisión educativa · '
            'no prescribe, calcula ni se incorpora automáticamente al expediente. '
            'La carga documental y el cotejo de fuentes siguen pendientes.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${catalog.sections.fold<int>(0, (total, section) => total + section.entries.length)} '
          'registros originales · ${catalog.additionalReferences.length} referencias complementarias',
        ),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('geriatric-literal-search'),
          decoration: const InputDecoration(
            labelText: 'Buscar texto literal',
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.search),
          ),
          onChanged: (value) => setState(() => query = value.trim()),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _filter<String>(
              key: const ValueKey('geriatric-category-filter'),
              label: 'Apartado',
              value: category,
              options: categories,
              onChanged: (value) => setState(() => category = value),
            ),
            _filter<String>(
              key: const ValueKey('geriatric-species-filter'),
              label: 'Especie',
              value: species,
              options: ['Todas', ...speciesOptions],
              onChanged: (value) => setState(() => species = value),
            ),
            _filter<String>(
              key: const ValueKey('geriatric-phase-filter'),
              label: 'Fase',
              value: phase,
              options: ['Todas', ...phaseOptions],
              onChanged: (value) => setState(() => phase = value),
            ),
            _filter<String>(
              key: const ValueKey('geriatric-source-filter'),
              label: 'Fuente',
              value: source,
              options: ['Todas', ...sourceOptions],
              onChanged: (value) => setState(() => source = value),
            ),
            _filter<String>(
              key: const ValueKey('geriatric-status-filter'),
              label: 'Estado',
              value: status,
              options: ['Todos', ...statusOptions],
              onChanged: (value) => setState(() => status = value),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text('${visible.length} registros visibles'),
        if (visible.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Text('No hay registros que coincidan con los filtros.'),
          )
        else
          SizedBox(
            height: 480,
            child: ListView.builder(
              key: const ValueKey('geriatric-results-list'),
              itemCount: visible.length,
              itemBuilder: (context, index) =>
                  _entryCard(context, visible[index]),
            ),
          ),
      ],
    );
  }

  List<String> _options(
    List<GeriatricAnesthesiaEntry> entries,
    String Function(GeriatricAnesthesiaEntry) field,
  ) =>
      entries
          .map(field)
          .where((value) => value.isNotEmpty)
          .toSet()
          .toList()
        ..sort();

  Widget _filter<T>({
    required Key key,
    required String label,
    required T value,
    required List<T> options,
    required ValueChanged<T> onChanged,
  }) =>
      SizedBox(
        width: 155,
        child: DropdownButtonFormField<T>(
          key: key,
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          ),
          items: [
            for (final option in options)
              DropdownMenuItem<T>(
                value: option,
                child: Text(option.toString(), overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (selected) {
            if (selected != null) onChanged(selected);
          },
        ),
      );

  Widget _entryCard(BuildContext context, GeriatricAnesthesiaEntry entry) {
    final title = entry.values['Fármaco'] ??
        entry.values['Parámetro'] ??
        entry.values['Fármaco / condición'] ??
        entry.values['Fuente'] ??
        entry.section;
    final url = entry.values['URL'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            Text(
              '${entry.section}'
              '${entry.originalRow == null ? '' : ' · fila original ${entry.originalRow}'}'
              ' · ${entry.status}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            for (final field in entry.values.entries)
              if (field.value.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('${field.key}: ${field.value}'),
                ),
            if (url != null)
              TextButton.icon(
                onPressed: () => _openReference(context, url),
                icon: const Icon(Icons.open_in_new),
                label: const Text('Abrir referencia original'),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openReference(BuildContext context, String value) async {
    final uri = Uri.tryParse(value);
    if (uri == null || !uri.hasScheme) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El enlace de referencia no es válido.')),
      );
      return;
    }
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir la referencia.')),
      );
    }
  }
}
