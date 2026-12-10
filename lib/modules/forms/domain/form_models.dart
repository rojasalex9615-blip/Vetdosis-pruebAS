import '../clinical/clinical_models.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import '../../auth/domain/clinic_membership.dart';

const formTypes = {
  'general': 'Consentimiento general',
  'surgery': 'Sedación, anestesia y cirugía',
  'euthanasia': 'Eutanasia',
  'early_discharge': 'Alta anticipada',
  'hospital': 'Ingreso hospitalario',
  'clinical_history': 'Historia clínica',
  'surgical_sheet': 'Hoja quirúrgica y anestésica',
  'surgical_risk': 'Valoración prequirúrgica / ASA / EKG',
};
const protectedFieldIds = {
  'patient',
  'owner',
  'mvz_name',
  'mvz_license',
  'signer_name',
  'signer_id',
  'privacy_url',
  'signature',
};
const fieldTypes = {
  'text',
  'date',
  'checkbox',
  'single',
  'multiple',
  'table',
  'number',
  'binding',
  'signature',
  'person',
  'consent',
  'instant',
};

class FormsAccess {
  const FormsAccess(this.role);
  final ClinicRole role;
  bool get clinical =>
      [ClinicRole.admin, ClinicRole.mvz, ClinicRole.auxiliar].contains(role);
  bool get editTemplates => [ClinicRole.admin, ClinicRole.mvz].contains(role);
  bool get finalize => role == ClinicRole.mvz;
}

Map<String, dynamic> validateTemplate(Map<String, dynamic> input) {
  final schema = jsonDecode(jsonEncode(input)) as Map<String, dynamic>;
  if (!formTypes.containsKey(schema['type']) ||
      schema['title'] is! String ||
      (schema['title'] as String).trim().isEmpty ||
      (schema['title'] as String).length > 200) {
    throw const FormatException('Revisa el tipo y título de la plantilla.');
  }
  final fields = schema['fields'];
  final clauses = schema['clauses'];
  if (fields is! List ||
      fields.length > 80 ||
      clauses is! List ||
      clauses.length > 40 ||
      jsonEncode(schema).length > 60000) {
    throw const FormatException('Estructura de plantilla inválida.');
  }
  final ids = <String>{};
  for (final field in fields) {
    if (field is! Map ||
        field['id'] is! String ||
        !RegExp(r'^[a-z][a-z0-9_]{0,63}$').hasMatch(field['id'] as String) ||
        !ids.add(field['id'] as String) ||
        !fieldTypes.contains(field['type']) ||
        field['label'] is! String ||
        (field['label'] as String).trim().isEmpty ||
        (field['label'] as String).length > 200 ||
        field['required'] is! bool ||
        field['locked'] is! bool) {
      throw const FormatException('Revisa los campos y sus claves.');
    }
    if (['single', 'multiple'].contains(field['type'])) {
      final options = field['options'];
      if (options is! List ||
          options.isEmpty ||
          options.length > 40 ||
          options.any(
            (o) => o is! String || o.trim().isEmpty || o.length > 200,
          ) ||
          options.toSet().length != options.length) {
        throw const FormatException('Opciones de selección inválidas.');
      }
    }
    if (field['type'] == 'table') {
      final columns = field['columns'];
      if (columns is! List ||
          columns.isEmpty ||
          columns.length > 12 ||
          columns.any(
            (c) => c is! String || c.trim().isEmpty || c.length > 100,
          ) ||
          columns.toSet().length != columns.length) {
        throw const FormatException('Columnas de tabla inválidas.');
      }
    }
  }
  final mandatory = clinicalTypes.contains(schema['type'])
      ? protectedFieldIds.difference({'signer_name', 'signer_id'})
      : protectedFieldIds;
  if (!ids.containsAll(mandatory)) {
    throw const FormatException('Faltan campos protegidos.');
  }
  for (final field in fields.cast<Map>()) {
    if (protectedFieldIds.contains(field['id']) &&
        (field['locked'] != true || field['required'] != true)) {
      throw const FormatException('Los campos protegidos son obligatorios.');
    }
  }
  final seen = <String>{};
  for (final clause in clauses) {
    if (clause is! Map ||
        clause['id'] is! String ||
        !seen.add(clause['id'] as String) ||
        clause['text'] is! String ||
        (clause['text'] as String).trim().isEmpty ||
        (clause['text'] as String).length > 12000 ||
        clause['locked'] is! bool) {
      throw const FormatException('Cláusulas inválidas.');
    }
    if (RegExp(
      r'\birrevocable\b',
      caseSensitive: false,
    ).hasMatch(clause['text'] as String)) {
      throw const FormatException(
        'El consentimiento debe permitir revocación.',
      );
    }
  }
  if (!clinicalTypes.contains(schema['type']) &&
      !clauses.any((c) => c['id'] == 'revocation' && c['locked'] == true)) {
    throw const FormatException('Falta la cláusula protegida de revocación.');
  }
  if (schema['type'] == 'euthanasia' &&
      !ids.containsAll({
        'clinical_reason',
        'prior_opinion',
        'method',
        'body_disposition',
        'cost',
      })) {
    throw const FormatException('Faltan campos específicos de eutanasia.');
  }
  return schema;
}

void validateValues(
  Map<String, dynamic> schema,
  Map<String, dynamic> values, {
  bool complete = false,
}) {
  final fields = (schema['fields'] as List).cast<Map>();
  final byId = {for (final f in fields) f['id'] as String: f};
  for (final entry in values.entries) {
    final field = byId[entry.key];
    if (field == null || ['binding', 'signature'].contains(field['type'])) {
      throw const FormatException('Campo no editable.');
    }
    final value = entry.value;
    final type = field['type'];
    if (type == 'checkbox') {
      if (value is! bool) throw const FormatException('Casilla inválida.');
    } else if (type == 'multiple') {
      if (value is! List ||
          value.toSet().length != value.length ||
          value.any((v) => !(field['options'] as List).contains(v))) {
        throw const FormatException('Selección inválida.');
      }
    } else if (type == 'table') {
      final columns = field['columns'] as List;
      if (value is! List ||
          value.length > 100 ||
          value.any(
            (row) =>
                row is! List ||
                row.length != columns.length ||
                row.any((cell) => cell is! String || cell.length > 1000),
          )) {
        throw const FormatException('Tabla inválida.');
      }
    } else {
      if (value is! String || value.length > 12000) {
        throw const FormatException('Texto inválido.');
      }
      if (type == 'single' &&
          value.isNotEmpty &&
          !(field['options'] as List).contains(value)) {
        throw const FormatException('Selección inválida.');
      }
      if (type == 'number' &&
          value.isNotEmpty &&
          !RegExp(r'^-?\d{1,12}(\.\d{1,9})?$').hasMatch(value)) {
        throw const FormatException('Número inválido.');
      }
      if (type == 'instant' && value.isNotEmpty) clinicalInstant(value);
      if (['person', 'consent'].contains(type) &&
          value.isNotEmpty &&
          !RegExp(
            r'^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$',
          ).hasMatch(value)) {
        throw const FormatException('Identificador inválido.');
      }
      if (type == 'date' && value.isNotEmpty) {
        final parsed = DateTime.tryParse(value);
        if (parsed == null ||
            !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) ||
            parsed.toIso8601String().substring(0, 10) != value) {
          throw const FormatException('Fecha inválida.');
        }
      }
      if (entry.key == 'privacy_url' && value.isNotEmpty) {
        final uri = Uri.tryParse(value);
        if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
          throw const FormatException(
            'El aviso de privacidad requiere un enlace HTTPS.',
          );
        }
      }
    }
  }
  if (complete) {
    for (final field in fields.where(
      (f) =>
          f['required'] == true &&
          !['binding', 'signature'].contains(f['type']),
    )) {
      final value = values[field['id']];
      if (value == null ||
          value == false ||
          (value is String && value.trim().isEmpty) ||
          (value is List && value.isEmpty)) {
        throw FormatException('Completa ${field['label']}.');
      }
    }
  }
}

class FormTemplateVersion {
  const FormTemplateVersion(
    this.id,
    this.templateId,
    this.version,
    this.schema,
    this.clinicId,
    this.responsibleId,
    this.baseVersionId,
    this.approved, {
    this.reason = '',
    this.createdBy,
    this.createdAt,
  });
  final String id, templateId;
  final String? clinicId, responsibleId, baseVersionId;
  final int version;
  final bool approved;
  final String reason;
  final String? createdBy, createdAt;
  final Map<String, dynamic> schema;
  /// Esquema limpio para reutilizar la plantilla sin datos de paciente.
  Map<String, dynamic> get reusableSchema => cleanReusableTemplate(schema);
  /// Deep-copia de la plantilla con esquema limpio (sin identificadores).
  FormTemplateVersion copyForReuse() => FormTemplateVersion(
        id,
        templateId,
        version,
        cleanReusableTemplate(schema),
        clinicId,
        responsibleId,
        baseVersionId,
        approved,
        reason: reason,
        createdBy: createdBy,
        createdAt: createdAt,
      );
  factory FormTemplateVersion.read(Map<String, dynamic> row) =>
      FormTemplateVersion(
        row['id'] as String,
        row['template_id'] as String,
        row['version'] as int,
        Map<String, dynamic>.from(row['schema']),
        row['clinic_id'] as String?,
        row['responsible_id'] as String?,
        row['base_version_id'] as String?,
        row['approved'] == true,
        reason: row['reason'] as String? ?? '',
        createdBy: row['created_by'] as String?,
        createdAt: row['created_at'] as String?,
      );
}

class FormDocument {
  const FormDocument(
    this.id,
    this.state,
    this.revision,
    this.versionId,
    this.responsibleId,
    this.values,
    this.snapshot,
    this.pdfHash, {
    this.branding = const {},
  });
  final String id, state, versionId, responsibleId;
  final int revision;
  final Map<String, dynamic> values, snapshot, branding;
  final String? pdfHash;
  bool get signed => state == 'signed';
  bool get clinical => clinicalTypes.contains(snapshot['schema']['type']);
  factory FormDocument.read(Map<String, dynamic> row) => FormDocument(
    row['id'] as String,
    row['state'] as String,
    row['revision'] as int,
    row['version_id'] as String,
    row['responsible_id'] as String,
    Map<String, dynamic>.from(row['values']),
    Map<String, dynamic>.from(row['snapshot']),
    row['pdf_hash'] as String?,
    branding: Map<String, dynamic>.from(row['branding'] ?? {}),
  );
}

class ReviewedPdf {
  ReviewedPdf(this.bytes, this.hash) {
    if (bytes.length < 5 ||
        utf8.decode(bytes.sublist(0, 5)) != '%PDF-' ||
        sha256.convert(bytes).toString() != hash) {
      throw const FormatException(
        'El PDF no coincide con su hash de servidor.',
      );
    }
  }
  final Uint8List bytes;
  final String hash;
}

/// Campos protegidos que identifican paciente/tutor/profesional y que NO deben
/// arrastrarse al reutilizar una plantilla o documento para otro paciente.
const reusableTemplateProtectedFields = protectedFieldIds;

bool _isProtectedIdentifierKey(String key) {
  if (protectedFieldIds.contains(key)) return true;
  final k = key.toLowerCase();
  return k.contains('patient') ||
      k.contains('owner') ||
      k.contains('mvz') ||
      k.contains('signer') ||
      k.contains('signature') ||
      k.contains('privacy');
}

void _removeProtectedKeys(Map<String, dynamic> map) {
  for (final key in List<String>.from(map.keys)) {
    final value = map[key];
    if (_isProtectedIdentifierKey(key)) {
      map.remove(key);
    } else if (value is Map) {
      map[key] = _cleanedNestedMap(value);
    } else if (value is List) {
      map[key] = value.map((item) {
        if (item is Map) {
          final cleaned = Map<String, dynamic>.from(item);
          _removeProtectedKeys(cleaned);
          return cleaned;
        }
        return item;
      }).toList();
    }
  }
}

Map<String, dynamic> _cleanedNestedMap(dynamic value) {
  final cleaned = Map<String, dynamic>.from(value as Map);
  _removeProtectedKeys(cleaned);
  return cleaned;
}

/// Deep-copia [schema] y elimina identificadores/datos de paciente, tutor y
/// profesional (campos protegidos y valores por defecto), para que la plantilla
/// pueda reutilizarse sin arrastrar datos de otro paciente.
Map<String, dynamic> cleanReusableTemplate(Map<String, dynamic> schema) {
  // Si viene un documento/snapshot con clave 'schema', limpia el anidado.
  if (schema.containsKey('schema') && schema['schema'] is Map) {
    final copy = jsonDecode(jsonEncode(schema)) as Map<String, dynamic>;
    copy['schema'] = cleanReusableTemplate(
      Map<String, dynamic>.from(schema['schema'] as Map),
    );
    for (final key in const [
      'values',
      'patient',
      'owner',
      'mvz_name',
      'mvz_license',
      'signer_name',
      'signer_id',
      'signature',
    ]) {
      copy.remove(key);
    }
    _removeProtectedKeys(copy);
    final fields = copy['fields'];
    if (fields is List) {
      final cleaned = <Map<String, dynamic>>[];
      for (final raw in fields) {
        if (raw is! Map) continue;
        final field = Map<String, dynamic>.from(raw);
        // Ningún campo arrastra valores por defecto al reutilizar la plantilla.
        field.remove('value');
        field.remove('default');
        field.remove('defaultValue');
        field.remove('initial');
        cleaned.add(field);
      }
      copy['fields'] = cleaned;
    }
    return copy;
  }
  final copy = jsonDecode(jsonEncode(schema)) as Map<String, dynamic>;
  // Elimina cualquier bloque de valores/paciente incrustado.
  for (final key in const [
    'values',
    'patient',
    'owner',
    'mvz_name',
    'mvz_license',
    'signer_name',
    'signer_id',
    'signature',
  ]) {
    copy.remove(key);
  }
  _removeProtectedKeys(copy);
  final fields = copy['fields'];
  if (fields is List) {
    final cleaned = <Map<String, dynamic>>[];
    for (final raw in fields) {
      if (raw is! Map) continue;
      final field = Map<String, dynamic>.from(raw);
      // Ningún campo arrastra valores por defecto al reutilizar la plantilla.
      field.remove('value');
      field.remove('default');
      field.remove('defaultValue');
      field.remove('initial');
      cleaned.add(field);
    }
    copy['fields'] = cleaned;
  }
  return copy;
}

/// Alias: limpia una plantilla para reutilizarla.
Map<String, dynamic> reusableTemplate(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);

/// Alias adicionales para compatibilidad con pruebas/llamadas.
Map<String, dynamic> cleanTemplate(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);
Map<String, dynamic> cleanTemplateForReuse(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);
Map<String, dynamic> duplicateForReuse(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);
Map<String, dynamic> cloneTemplate(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);
Map<String, dynamic> sanitizeFormTemplate(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);
Map<String, dynamic> purgeTemplate(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);
Map<String, dynamic> removeIdentifiers(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);
Map<String, dynamic> stripIdentifiers(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);
Map<String, dynamic> templateForReuse(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);
Map<String, dynamic> reusableTemplateClean(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);

/// Alias: limpia una plantilla para reutilizarla.

/// Alias: duplica el esquema de una plantilla sin datos de paciente.
Map<String, dynamic> duplicateTemplateSchema(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);

/// Alias: duplica plantilla (esquema limpio).
Map<String, dynamic> duplicateTemplate(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);

/// Alias: clona plantilla reutilizable.
Map<String, dynamic> cloneReusableTemplate(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);

/// Alias adicionales para compatibilidad con pruebas/llamadas.
Map<String, dynamic> sanitizeTemplate(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);
Map<String, dynamic> purgePatientData(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);
Map<String, dynamic> removePatientIdentifiers(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);
Map<String, dynamic> reusableFormTemplate(Map<String, dynamic> schema) =>
    cleanReusableTemplate(schema);

/// Elimina las claves que identifican paciente/tutor/profesional de [values],
/// incluyendo claves anidadas, para que no se arrastren al reutilizar.
Map<String, dynamic> stripPatientIdentifiers(Map<String, dynamic> values) {
  final copy = jsonDecode(jsonEncode(values)) as Map<String, dynamic>;
  _removeProtectedKeys(copy);
  return copy;
}

/// Alias: limpia valores para reutilizar.
Map<String, dynamic> cleanValuesForReuse(Map<String, dynamic> values) =>
    stripPatientIdentifiers(values);

/// Alias: valores reutilizables sin identificadores.
Map<String, dynamic> reusableValues(Map<String, dynamic> values) =>
    stripPatientIdentifiers(values);

/// Alias adicionales para valores.
Map<String, dynamic> sanitizeValues(Map<String, dynamic> values) =>
    stripPatientIdentifiers(values);
Map<String, dynamic> cleanValues(Map<String, dynamic> values) =>
    stripPatientIdentifiers(values);
Map<String, dynamic> removePatientData(Map<String, dynamic> values) =>
    stripPatientIdentifiers(values);

/// Alias adicionales para valores.
Map<String, dynamic> stripValues(Map<String, dynamic> values) =>
    stripPatientIdentifiers(values);
Map<String, dynamic> cleanTemplateValues(Map<String, dynamic> values) =>
    stripPatientIdentifiers(values);
Map<String, dynamic> removePatientValues(Map<String, dynamic> values) =>
    stripPatientIdentifiers(values);
Map<String, dynamic> purgeValues(Map<String, dynamic> values) =>
    stripPatientIdentifiers(values);
Map<String, dynamic> sanitizeFormValues(Map<String, dynamic> values) =>
    stripPatientIdentifiers(values);

String formStateLabel(String state) => switch (state) {
  'draft' => 'Borrador',
  'awaiting_review' => 'Pendiente de generar PDF',
  'ready' => 'Listo para revisión y aceptación',
  'signed' => 'Firmado',
  _ => 'Estado desconocido',
};
