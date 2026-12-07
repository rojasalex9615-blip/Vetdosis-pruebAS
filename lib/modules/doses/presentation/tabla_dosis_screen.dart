import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../vet_ui/vet_icons.dart';
import '../domain/tabla_dosis.dart';

typedef CompartirCsv = Future<void> Function(String nombre, String contenido);

Future<void> compartirCsvDelSistema(String nombre, String contenido) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(Uint8List.fromList(utf8.encode(contenido)), mimeType: 'text/csv', name: nombre)],
      fileNameOverrides: [nombre],
      title: 'Tabla acumulativa de dosis',
    ),
  );
}

/// Tabla acumulativa de dosis: las 15 columnas de los dos catálogos en una
/// sola lista de consulta.
class TablaDosisScreen extends StatefulWidget {
  const TablaDosisScreen({super.key, required this.tabla, this.compartir});

  final TablaDosis tabla;
  final CompartirCsv? compartir;

  @override
  State<TablaDosisScreen> createState() => _TablaDosisScreenState();
}

class _TablaDosisScreenState extends State<TablaDosisScreen> {
  final search = TextEditingController();
  String consulta = '';
  OrigenDosis? origen;
  String? especie;
  bool exportando = false;
  String? mensaje;

  @override
  void initState() {
    super.initState();
    search.addListener(() {
      if (mounted) setState(() => consulta = search.text);
    });
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filas = widget.tabla.buscar(
      consulta,
      origen: origen,
      especie: especie,
    );
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
        Text('Tabla acumulativa de dosis', style: theme.textTheme.titleLarge),
        Text(widget.tabla.nota, style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        Text(
          '${widget.tabla.filas.length} filas · '
          '${widget.tabla.dePrincipios} de principios activos · '
          '${widget.tabla.deMarcas} de marcas',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: search,
          decoration: const InputDecoration(
            labelText: 'Buscar en las 15 columnas',
            prefixIcon: Icon(VetIcons.search),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Todo'),
              selected: origen == null,
              onSelected: (_) => setState(() => origen = null),
            ),
            for (final opcion in OrigenDosis.values)
              ChoiceChip(
                label: Text(opcion.etiqueta),
                selected: origen == opcion,
                onSelected: (_) => setState(() => origen = opcion),
              ),
          ],
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String?>(
          initialValue: especie,
          decoration: const InputDecoration(labelText: 'Especie'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Todas')),
            for (final valor in widget.tabla.especies)
              DropdownMenuItem(value: valor, child: Text(valor)),
          ],
          onChanged: (valor) => setState(() => especie = valor),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: filas.isEmpty || exportando
              ? null
              : () => _exportar(filas),
          icon: const Icon(VetIcons.documentScan),
          label: Text(
            filas.isEmpty
                ? 'Sin filas para exportar'
                : 'Exportar ${filas.length} filas a CSV',
          ),
        ),
        if (mensaje != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(mensaje!, style: theme.textTheme.bodySmall),
          ),
        const SizedBox(height: 12),
        Text(
          filas.isEmpty
              ? 'Ninguna fila coincide con la búsqueda.'
              : '${filas.length} filas',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          sliver: SliverList.builder(
            itemCount: filas.length,
            itemBuilder: (context, index) => _FilaCard(filas[index]),
          ),
        ),
      ],
    );
  }

  /// Exporta lo que está en pantalla, no el catálogo completo: el MVZ filtra
  /// por especie o por marca y se lleva exactamente lo que está viendo.
  Future<void> _exportar(List<FilaDosis> filas) async {
    setState(() {
      exportando = true;
      mensaje = null;
    });
    try {
      final csv = tablaDosisCsv(filas);
      final nombre = 'tabla-dosis-${filas.length}-filas.csv';
      final entrega = widget.compartir ?? compartirCsvDelSistema;
      await entrega(nombre, csv);
      if (mounted) {
        setState(
          () => mensaje =
              'CSV de ${filas.length} filas con las 15 columnas, listo para '
              'compartir.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => mensaje = 'No se pudo preparar el CSV. Intenta de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => exportando = false);
    }
  }
}

class _FilaCard extends StatelessWidget {
  const _FilaCard(this.fila);

  final FilaDosis fila;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Chip(
                  label: Text(fila.origen.etiqueta),
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(fila.titulo, style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            if (fila.advertencias.isNotEmpty) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final aviso in fila.advertencias)
                    Chip(
                      avatar: const Icon(Icons.warning_amber_rounded, size: 16),
                      label: Text(aviso),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: theme.colorScheme.errorContainer,
                      labelStyle: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 4),
            for (final campo in fila.columnas.entries.skip(1))
              _Campo(campo.key, campo.value),
          ],
        ),
      ),
    );
  }
}

class _Campo extends StatelessWidget {
  const _Campo(this.etiqueta, this.valor);

  final String etiqueta, valor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$etiqueta: ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: valor),
          ],
        ),
        style: theme.textTheme.bodySmall,
      ),
    );
  }
}
