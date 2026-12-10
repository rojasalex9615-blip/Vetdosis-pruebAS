import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const _prefix = 'assets/clinical/senasica_registry_v1';
const _sources = [
  'SENASICA · Farmacéuticos, 2.ª quincena de octubre de 2026',
  'SENASICA · Grupo I, febrero de 2026',
  'SENASICA · Biológicos 2026',
];

bool showSenasicaReference(String channel) => const {
  'beta',
  'integration',
  'integracion',
  'profesores',
}.contains(channel);

class SenasicaReferenceScreen extends StatefulWidget {
  const SenasicaReferenceScreen({super.key, this.byIngredient = false});
  final bool byIngredient;

  @override
  State<SenasicaReferenceScreen> createState() =>
      _SenasicaReferenceScreenState();
}

class _SenasicaReferenceScreenState extends State<SenasicaReferenceScreen> {
  static Future<_Registry>? _cached;
  late Future<_Registry> _catalog = _cached ??= _loadRegistry();
  String _query = '';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.byIngredient
              ? 'Principios activos · SENASICA'
              : 'Marcas · SENASICA',
        ),
      ),
      body: FutureBuilder<_Registry>(
        future: _catalog,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() {
                  _catalog = _cached = _loadRegistry();
                }),
                child: const Text('No se pudo abrir el padrón. Reintentar'),
              ),
            );
          }
          final catalog = snapshot.data;
          if (catalog == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final needles = _fold(_query)
              .split(RegExp(r'\s+'))
              .where((term) => term.isNotEmpty)
              .toList(growable: false);
          final products = catalog.products.values
              .where(
                (p) =>
                    !widget.byIngredient &&
                    needles.every((term) => p.search.contains(term)),
              )
              .toList(growable: false);
          final ingredients = catalog.ingredients.keys
              .where(
                (name) =>
                    widget.byIngredient &&
                    needles.every((term) => _fold(name).contains(term)),
              )
              .toList(growable: false);
          final count = widget.byIngredient
              ? ingredients.length
              : products.length;
          return Column(
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  'Referencia documental. No valida una pauta ni habilita cálculos.',
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  key: const ValueKey('senasica-search'),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    labelText: widget.byIngredient
                        ? 'Buscar principio activo'
                        : 'Buscar marca, titular o registro',
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              Text('$count resultados'),
              Expanded(
                child: ListView.builder(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  itemCount: count,
                  itemBuilder: (context, index) {
                    if (widget.byIngredient) {
                      final name = ingredients[index];
                      return ListTile(
                        title: Text(name),
                        subtitle: const Text(
                          'Nombre literal en padrón Grupo I',
                        ),
                        onTap: () => _openIngredient(context, name, catalog),
                      );
                    }
                    return _ProductTile(product: products[index]);
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openIngredient(BuildContext context, String name, _Registry catalog) {
    final brands = catalog.ingredients[name]!;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(name)),
          body: ListView.builder(
            itemCount: brands.length + 1,
            itemBuilder: (_, i) => i == 0
                ? const ListTile(
                    title: Text(
                      'Marcas vinculadas por registro en la fuente. No es una pauta.',
                    ),
                  )
                : _ProductTile(product: catalog.products[brands[i - 1]]!),
          ),
        ),
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({required this.product});
  final _Product product;

  @override
  Widget build(BuildContext context) {
    final primary = product.observations.first;
    return ListTile(
      title: Text(primary.name),
      subtitle: Text('${primary.holder} · Registro ${product.displayId}'),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(primary.name)),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text('Registro sanitario: ${product.displayId}'),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Ficha de referencia · Sin pauta en este padrón'),
                  subtitle: Text(
                    'El registro no confirma una posología ni sustituye la etiqueta.',
                  ),
                ),
                for (final row in product.observations)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(row.name),
                    subtitle: Text(
                      [
                        row.holder,
                        if (row.species.isNotEmpty && !row.review)
                          'Especies según padrón: ${row.species}',
                        if (row.review)
                          'Datos de esta fila pendientes de cotejo',
                        if (row.source == 1)
                          'Grupo I según el padrón de febrero de 2026',
                        '${_sources[row.source]} · p. ${row.page}, fila ${row.line}',
                      ].where((s) => s.isNotEmpty).join('\n'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Observation {
  _Observation(List<Object?> row)
    : name = row[0]! as String,
      holder = row[1]! as String,
      species = row[2]! as String,
      source = row[3]! as int,
      page = row[4]! as int,
      line = row[5]! as int,
      review = row[6]! as bool,
      registration = row[7]! as String;

  final String name, holder, species, registration;
  final int source, page, line;
  final bool review;
}

class _Product {
  _Product(this.id, this.observations)
    : search = _fold(
        [
          id,
          observations.first.registration,
          for (final row in observations) ...[row.name, row.holder],
        ].join(' '),
      );

  final String id, search;
  final List<_Observation> observations;
  String get displayId => observations.first.registration;
}

class _Registry {
  _Registry(this.products, this.ingredients);
  final Map<String, _Product> products;
  final Map<String, List<String>> ingredients;
}

String _fold(String value) => value
    .toLowerCase()
    .replaceAll(RegExp('[áàäâ]'), 'a')
    .replaceAll(RegExp('[éèëê]'), 'e')
    .replaceAll(RegExp('[íìïî]'), 'i')
    .replaceAll(RegExp('[óòöô]'), 'o')
    .replaceAll(RegExp('[úùüû]'), 'u');

Future<_Registry> _loadRegistry() async {
  final manifest = jsonDecode(
    await rootBundle.loadString('$_prefix.manifest.json'),
  ) as Map<String, Object?>;
  if (manifest['version'] != 1) {
    throw const FormatException('Versión del padrón');
  }
  final parts = manifest['parts']! as int;
  final encoded = (await Future.wait([
    for (var part = 0; part < parts; part++)
      rootBundle.loadString('$_prefix.part$part.txt'),
  ])).join();
  final object = jsonDecode(
    utf8.decode(GZipDecoder().decodeBytes(base64Decode(encoded))),
  ) as Map<String, Object?>;
  final products = <String, _Product>{};
  for (final entry in object['products']! as List<Object?>) {
    final value = entry! as List<Object?>;
    final id = value[0]! as String;
    final observations = (value[1]! as List<Object?>)
        .map((row) => _Observation(row! as List<Object?>))
        .toList(growable: false);
    products[id] = _Product(id, observations);
  }
  final ingredients = <String, List<String>>{};
  for (final entry in object['ingredients']! as List<Object?>) {
    final value = entry! as List<Object?>;
    ingredients[value[0]! as String] = (value[1]! as List<Object?>)
        .cast<String>();
  }
  if (products.length != manifest['products'] ||
      ingredients.length != manifest['ingredients']) {
    throw const FormatException('Padrón incompleto');
  }
  final ordered = products.values.toList()
    ..sort((a, b) {
      final result = _fold(a.observations.first.name)
          .compareTo(_fold(b.observations.first.name));
      return result != 0 ? result : a.id.compareTo(b.id);
    });
  return _Registry({for (final p in ordered) p.id: p}, ingredients);
}
