import 'dart:convert';

import 'package:flutter/services.dart';

class GeriatricAnesthesiaCatalog {
  GeriatricAnesthesiaCatalog({
    required this.status,
    required this.purpose,
    required this.clinicalCalculationEnabled,
    required this.sections,
    required this.additionalReferences,
  });

  static const assetPath = 'assets/clinical/geriatria_revision_v1.json';

  final String status;
  final String purpose;
  final bool clinicalCalculationEnabled;
  final List<GeriatricAnesthesiaSection> sections;
  final List<GeriatricAnesthesiaEntry> additionalReferences;

  static Future<GeriatricAnesthesiaCatalog> load({
    AssetBundle? bundle,
  }) async {
    final source = await (bundle ?? rootBundle).loadString(assetPath);
    final decoded = jsonDecode(source);
    if (decoded is! Map) {
      throw const FormatException('El catálogo geriátrico no tiene un objeto raíz.');
    }
    return GeriatricAnesthesiaCatalog.fromJson(
      Map<String, dynamic>.from(decoded),
    );
  }

  factory GeriatricAnesthesiaCatalog.fromJson(Map<String, dynamic> json) {
    if (json['schema_version'] != 1) {
      throw const FormatException('Versión del catálogo geriátrico no compatible.');
    }
    if (json['status'] != 'no_validado' ||
        json['clinical_calculation_enabled'] != false) {
      throw const FormatException(
        'El catálogo debe mantenerse en revisión y sin cálculo clínico.',
      );
    }

    final rawSections = json['sections'];
    if (rawSections is! Map) {
      throw const FormatException('Faltan las secciones del catálogo geriátrico.');
    }
    final sections = <GeriatricAnesthesiaSection>[];
    for (final sectionEntry in rawSections.entries) {
      final rawSection = sectionEntry.value;
      if (rawSection is! Map) {
        throw const FormatException('Sección del catálogo no válida.');
      }
      final section = Map<String, dynamic>.from(rawSection);
      final columns = (section['columns'] as List).cast<String>();
      final rows = <GeriatricAnesthesiaEntry>[];
      for (final rawRow in section['rows'] as List) {
        if (rawRow is! Map) {
          throw const FormatException('Fila del catálogo no válida.');
        }
        final row = Map<String, dynamic>.from(rawRow);
        final rawValues = row['values'] as List;
        if (rawValues.length != columns.length) {
          throw const FormatException(
            'La fila no coincide con los encabezados originales.',
          );
        }
        rows.add(GeriatricAnesthesiaEntry(
          section: sectionEntry.key as String,
          originalRow: row['row'] as int?,
          values: {
            for (var index = 0; index < columns.length; index++)
              columns[index]: rawValues[index]?.toString() ?? '',
          },
          status: json['status'] as String,
        ));
      }
      sections.add(GeriatricAnesthesiaSection(
        name: sectionEntry.key as String,
        columns: columns,
        entries: rows,
      ));
    }

    final references = <GeriatricAnesthesiaEntry>[];
    for (final rawReference in json['additional_references'] as List) {
      if (rawReference is! Map) {
        throw const FormatException('Referencia complementaria no válida.');
      }
      final reference = Map<String, dynamic>.from(rawReference);
      final values = <String, String>{
        'Fuente': reference['source']?.toString() ?? '',
        'Tema para cotejo': reference['review_topic']?.toString() ?? '',
        'Estado': reference['status']?.toString() ?? 'no_indicado',
      };
      final url = reference['url']?.toString();
      if (url != null && url.isNotEmpty) values['URL'] = url;
      final doi = reference['doi']?.toString();
      if (doi != null && doi.isNotEmpty) values['DOI'] = doi;
      references.add(GeriatricAnesthesiaEntry(
        section: 'Referencias complementarias',
        values: values,
        status: reference['status']?.toString() ?? 'no_indicado',
      ));
    }

    return GeriatricAnesthesiaCatalog(
      status: json['status'] as String,
      purpose: json['purpose'] as String,
      clinicalCalculationEnabled: json['clinical_calculation_enabled'] as bool,
      sections: sections,
      additionalReferences: references,
    );
  }
}

class GeriatricAnesthesiaSection {
  const GeriatricAnesthesiaSection({
    required this.name,
    required this.columns,
    required this.entries,
  });

  final String name;
  final List<String> columns;
  final List<GeriatricAnesthesiaEntry> entries;
}

class GeriatricAnesthesiaEntry {
  const GeriatricAnesthesiaEntry({
    required this.section,
    required this.values,
    required this.status,
    this.originalRow,
  });

  final String section;
  final int? originalRow;
  final Map<String, String> values;
  final String status;

  String get source => values['Fuente'] ?? '';
  String get species => values['Especie'] ?? '';
  String get phase => values['Categoría'] ?? '';
}
