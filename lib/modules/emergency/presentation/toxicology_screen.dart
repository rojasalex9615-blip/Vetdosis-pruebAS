import 'package:flutter/material.dart';
import '../domain/toxicology_catalog.dart';

/// Pantalla de registro toxicologico descriptivo.
///
/// Conserva el formulario y contrato de retorno originales (kind, observed_at,
/// fields). Anade consulta opcional de referencias bibliográficas desde un
/// [ToxicologyCatalog] inyectado; la consulta no modifica el formulario ni
/// crea evento. No calcula antidotos ni prescribe tratamiento.
class ToxicologyScreen extends StatefulWidget {
  const ToxicologyScreen({
    super.key,
    required this.species,
    this.catalog,
  });
  final String species;

  /// Catalogo opcional de variantes toxicologicas para consulta bibliográfica.
  final ToxicologyCatalog? catalog;
  @override
  State<ToxicologyScreen> createState() => _ToxicologyScreenState();
}

class _ToxicologyScreenState extends State<ToxicologyScreen> {
  final fields = {
    for (final label in [
      'Agente sospechoso o confirmado',
      'Producto y concentración',
      'Vía de exposición',
      'Cantidad estimada y unidad',
      'Fecha y hora de exposición',
      'Manifestaciones clínicas',
      'Pruebas diagnósticas',
      'Actuaciones realizadas',
      'Respuesta y seguimiento'
    ])
      label: TextEditingController(),
  };
  @override
  void dispose() {
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void finish() {
    final values = <String, String>{
      for (final entry in fields.entries)
        if (entry.value.text.trim().isNotEmpty)
          entry.key: entry.value.text.trim(),
    };
    if (values.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Registra al menos un dato de exposición o hallazgo.')));
      return;
    }
    Navigator.pop(context, <String, Object>{
      'kind': 'toxicology',
      'observed_at': DateTime.now().toUtc().toIso8601String(),
      'fields': values,
    });
  }

  Future<void> _consultReferences() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _ToxicologyReferenceDialog(
        species: widget.species,
        catalog: widget.catalog,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Toxicología e intoxicaciones')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(widget.species),
            const Text(
                'Registro descriptivo. No identifica automáticamente el tóxico ni prescribe tratamiento.'),
            if (widget.catalog != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  onPressed: _consultReferences,
                  icon: const Icon(Icons.menu_book),
                  label: const Text('Consultar referencias toxicológicas'),
                ),
              ),
            if (widget.catalog == null)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Consulta bibliográfica no disponible en esta sesión.',
                  style: TextStyle(fontStyle: FontStyle.italic),
                ),
              ),
            for (final entry in fields.entries)
              TextField(
                controller: entry.value,
                maxLines: 2,
                decoration: InputDecoration(labelText: entry.key),
              ),
            const SizedBox(height: 16),
            FilledButton(
                onPressed: finish, child: const Text('Continuar con borrador')),
          ],
        ),
      );
}

/// Dialogo de consulta bibliográfica de toxicologia.
///
/// Busca variantes por agente o alias dentro de la especie del paciente.
/// No modifica el registro ni crea evento.
class _ToxicologyReferenceDialog extends StatefulWidget {
  const _ToxicologyReferenceDialog({
    required this.species,
    this.catalog,
  });
  final String species;
  final ToxicologyCatalog? catalog;

  @override
  State<_ToxicologyReferenceDialog> createState() =>
      _ToxicologyReferenceDialogState();
}

class _ToxicologyReferenceDialogState
    extends State<_ToxicologyReferenceDialog> {
  final _search = TextEditingController();
  List<ToxicologyVariant> _results = const [];
  bool _searched = false;

  @override
  void initState() {
    super.initState();
    _runSearch();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _runSearch() {
    final catalog = widget.catalog;
    if (catalog == null) {
      setState(() {
        _results = const [];
        _searched = true;
      });
      return;
    }
    setState(() {
      _results = catalog.search(species: widget.species, query: _search.text);
      _searched = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final catalog = widget.catalog;
    final isEmpty = catalog == null || catalog.entries.isEmpty;
    return Dialog(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Referencias toxicológicas',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text('Especie del paciente: ${widget.species}'),
            const SizedBox(height: 8),
            if (isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Sin catálogo bibliografico disponible.\nNo se muestran datos no verificados.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontStyle: FontStyle.italic),
                ),
              )
            else ...[
              TextField(
                controller: _search,
                decoration: const InputDecoration(
                  labelText: 'Buscar por agente o alias',
                  prefixIcon: Icon(Icons.search),
                ),
                onSubmitted: (_) => _runSearch(),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: (MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom - 260).clamp(80.0, 320.0).toDouble(),
                child: _results.isEmpty
                    ? Center(
                        child: Text(_searched
                            ? 'Sin resultados para "${_search.text}" en ${widget.species}.'
                            : 'Escribe para buscar.'),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: _results.length,
                        itemBuilder: (_, index) {
                          final v = _results[index];
                          return Card(
                            child: ExpansionTile(
                              title: Text(v.agent),
                              subtitle: Text(v.species),
                              children: [
                                _DetailRow('Fuente', v.source),
                                _DetailRow('Localizador', v.locator),
                                if (v.context != null)
                                  _DetailRow('Contexto', v.context!),
                                _DetailRow('Contraste de fuente', v.sourceContrast == 'original_checked_for_extracted_fields' ? 'Fuente original contrastada' : v.sourceContrast),
                                _DetailRow('Revisión clínica', v.clinicalReview == 'pending' ? 'Pendiente de revisión MVZ' : v.clinicalReview),
                                if (v.details.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 8),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text('Detalles',
                                            style: TextStyle(
                                                fontWeight:
                                                    FontWeight.bold)),
                                        for (final entry in v.details.entries)
                                          Padding(
                                            padding: const EdgeInsets.only(
                                                top: 2),
                                            child: Text(
                                                '${_detailLabels[entry.key] ?? entry.key}: ${entry.value}'),
                                          ),
                                      ],
                                    ),
                                  ),
                                if (v.aliases.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16, vertical: 4),
                                    child: Text(
                                        'Alias: ${v.aliases.join(', ')}',
                                        style: const TextStyle(
                                            fontStyle: FontStyle.italic)),
                                  ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 4),
                                  child: Text(
                                    'Consulta bibliográfica. No sustituye valoración clínica ni prescribe tratamiento.',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontStyle: FontStyle.italic),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

const _detailLabels = {
  'exposure': 'Exposición', 'mechanism': 'Mecanismo',
  'signs': 'Signos clínicos', 'onset': 'Inicio',
  'diagnosis': 'Diagnóstico', 'treatmentSummary': 'Tratamiento descrito por la fuente',
  'reviewNotes': 'Notas de revisión',
};

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('$label: ', style: const TextStyle(fontWeight: FontWeight.bold)),
            Expanded(child: Text(value)),
          ],
        ),
      );
}
