import 'package:flutter/material.dart';
import '../data/toxicology_catalog_loader.dart';
import '../domain/toxicology_catalog.dart';

class ToxicologyScreen extends StatefulWidget {
  const ToxicologyScreen({super.key, required this.species,
    this.reviewChannel = const String.fromEnvironment('APP_CHANNEL'),
  });
  final String species;
  final String reviewChannel;
  @override
  State<ToxicologyScreen> createState() => _ToxicologyScreenState();
}

class _ToxicologyScreenState extends State<ToxicologyScreen> {
  final fields = {
    for (final label in ['Agente sospechoso o confirmado', 'Producto y concentración',
      'Vía de exposición', 'Cantidad estimada y unidad', 'Fecha y hora de exposición',
      'Manifestaciones clínicas', 'Pruebas diagnósticas', 'Actuaciones realizadas',
      'Respuesta y seguimiento'])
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
        if (entry.value.text.trim().isNotEmpty) entry.key: entry.value.text.trim(),
    };
    if (values.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Registra al menos un dato de exposición o hallazgo.')));
      return;
    }
    Navigator.pop(context, <String, Object>{
      'kind': 'toxicology',
      'observed_at': DateTime.now().toUtc().toIso8601String(),
      'fields': values,
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Toxicología e intoxicaciones')),
    body: ListView(padding: const EdgeInsets.all(16), children: [
      Text(widget.species),
      const Text('Registro descriptivo. No identifica automáticamente el tóxico ni prescribe tratamiento.'),
      if (widget.reviewChannel == 'beta')
        OutlinedButton(
          onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => _ToxicologyReferenceDialog(species: widget.species),
          ),
          child: const Text('Consultar referencias no validadas'),
        ),
      for (final entry in fields.entries)
        TextField(controller: entry.value, maxLines: 2,
          decoration: InputDecoration(labelText: entry.key)),
      const SizedBox(height: 16),
      FilledButton(onPressed: finish, child: const Text('Continuar con borrador')),
    ]),
  );
}

class _ToxicologyReferenceDialog extends StatefulWidget {
  const _ToxicologyReferenceDialog({required this.species});
  final String species;

  @override
  State<_ToxicologyReferenceDialog> createState() =>
      _ToxicologyReferenceDialogState();
}

class _ToxicologyReferenceDialogState extends State<_ToxicologyReferenceDialog> {
  Future<ToxicologyCatalog>? catalog;
  String query = '';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Biblioteca toxicológica en revisión'),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Referencias no validadas. Solo revisión documental. '
              'No identifican el tóxico, no prescriben ni calculan dosis.',
            ),
            Text('Especie registrada: ${widget.species}'),
            if (catalog == null)
              OutlinedButton(
                onPressed: () => setState(() {
                  catalog = loadToxicologyCatalog(includeStagedGlm: true);
                }),
                child: const Text('Abrir catálogo ampliado para revisión'),
              )
            else
              FutureBuilder<ToxicologyCatalog>(
                future: catalog,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError || !snapshot.hasData) {
                    return Column(children: [
                      const Text('No se pudo cargar la biblioteca local.'),
                      TextButton(
                        onPressed: () => setState(() {
                          catalog = loadToxicologyCatalog(includeStagedGlm: true);
                        }),
                        child: const Text('Reintentar'),
                      ),
                    ]);
                  }
                  final rows = snapshot.data!.search(
                    species: widget.species,
                    query: query,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        decoration: const InputDecoration(
                          labelText: 'Buscar agente o sinónimo',
                        ),
                        onChanged: (value) => setState(() => query = value),
                      ),
                      Text('${rows.length} referencias para esta especie'),
                      if (rows.isEmpty)
                        const Text('Sin coincidencias para esta especie. No se extrapolan otras especies.'),
                      for (final row in rows)
                        ExpansionTile(
                          key: ValueKey(row.id),
                          title: Text(row.agent),
                          subtitle: Text('${row.species} · No validada'),
                          children: [
                            ListTile(
                              title: Text(row.source),
                              subtitle: Text(row.locator),
                            ),
                            Text('ID: ${row.id}'),
                            Text('Contraste: ${row.sourceContrast}'),
                            Text('Revisión clínica: ${row.clinicalReview}'),
                            if (row.context != null) Text(row.context!),
                            // Never copy unreviewed treatment into the event.
                            for (final key in const [
                              'exposure', 'mechanism', 'signs', 'onset',
                              'diagnosis', 'reviewNotes',
                            ])
                              if (row.details.containsKey(key))
                                ListTile(
                                  title: Text(const {
                                    'exposure': 'Exposición',
                                    'mechanism': 'Mecanismo',
                                    'signs': 'Signos descritos',
                                    'onset': 'Inicio descrito',
                                    'diagnosis': 'Información diagnóstica',
                                    'reviewNotes': 'Notas de revisión',
                                  }[key]!),
                                  subtitle: Text(row.details[key]!),
                                ),
                          ],
                        ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cerrar referencias'),
      ),
    ],
  );
}
