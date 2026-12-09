import 'dart:collection';
import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'form_models.dart';

/// Valor sugerido automáticamente para un campo de una plantilla.
/// [source] es una etiqueta legible del origen (p. ej. "Expediente del
/// paciente"); nunca debe llevar secretos ni datos de otro paciente.
class AutoFieldSuggestion {
  const AutoFieldSuggestion(this.fieldId, this.value, this.source);
  final String fieldId, source;
  final Object? value;
}

/// Borrador de documento con campos prellenados que la persona debe revisar.
///
/// Reglas (UX05):
/// - Nunca rellena campos protegidos, de vinculación ni de firma.
/// - Cada valor automático queda *pendiente* hasta que se edita o se confirma
///   de forma explícita, campo por campo. No existe "confirmar todo".
/// - No firma, no finaliza y no cambia el estado del documento en servidor:
///   solo produce valores listos para el flujo existente de `FormDocument`
///   (borrador → revisión → firmado, donde finalizar sigue siendo del MVZ).
/// - Inmutable: cada operación devuelve un borrador nuevo.
class AutoDocumentDraft {
  AutoDocumentDraft._(
    this.schema,
    Map<String, Object?> values,
    Map<String, String> sources,
    Set<String> pending,
    List<String> rejected,
  ) : values = Map.unmodifiable(values),
      sources = Map.unmodifiable(sources),
      _pending = Set.unmodifiable(pending),
      rejectedFieldIds = List.unmodifiable(rejected);

  final Map<String, dynamic> schema;

  /// Valores actuales (automáticos, editados o confirmados).
  final Map<String, Object?> values;

  /// Origen de cada valor que entró como sugerencia automática.
  final Map<String, String> sources;

  /// Sugerencias descartadas por no ser seguras o válidas.
  final List<String> rejectedFieldIds;
  final Set<String> _pending;

  /// Campos automáticos aún sin edición ni confirmación explícita.
  List<String> get pendingFieldIds => (_pending.toList()..sort());
  bool get readyForReview => _pending.isEmpty;

  /// Huella estable del contenido; cambia si cualquier valor cambia.
  String get contentHash {
    final sorted = SplayTreeMap<String, Object?>.of(values);
    return sha256.convert(utf8.encode(jsonEncode(sorted))).toString();
  }

  static Map<String, Map> _fieldsById(Map<String, dynamic> schema) => {
    for (final f in (schema['fields'] as List).cast<Map>())
      f['id'] as String: f,
  };

  /// Construye el borrador. Cada sugerencia se valida por separado: una
  /// inválida se descarta y se informa en [rejectedFieldIds], sin tumbar el
  /// resto. Valores vacíos se ignoran (no se inventa dato).
  factory AutoDocumentDraft.build(
    Map<String, dynamic> schema,
    List<AutoFieldSuggestion> suggestions,
  ) {
    final byId = _fieldsById(schema);
    final values = <String, Object?>{};
    final sources = <String, String>{};
    final rejected = <String>[];
    for (final s in suggestions) {
      final field = byId[s.fieldId];
      final value = s.value;
      final empty =
          value == null ||
          (value is String && value.trim().isEmpty) ||
          (value is List && value.isEmpty);
      if (empty) continue;
      if (field == null ||
          protectedFieldIds.contains(s.fieldId) ||
          ['binding', 'signature'].contains(field['type']) ||
          s.source.trim().isEmpty ||
          s.source.length > 100 ||
          values.containsKey(s.fieldId)) {
        rejected.add(s.fieldId);
        continue;
      }
      try {
        validateValues(schema, {s.fieldId: value});
      } on FormatException {
        rejected.add(s.fieldId);
        continue;
      }
      values[s.fieldId] = value;
      sources[s.fieldId] = s.source.trim();
    }
    return AutoDocumentDraft._(
      schema,
      values,
      sources,
      values.keys.toSet(),
      rejected,
    );
  }

  /// La persona edita un campo: se valida y queda confirmado por edición.
  AutoDocumentDraft edit(String fieldId, Object? value) {
    final field = _fieldsById(schema)[fieldId];
    if (field == null ||
        protectedFieldIds.contains(fieldId) ||
        ['binding', 'signature'].contains(field['type'])) {
      throw const FormatException('Campo no editable.');
    }
    validateValues(schema, {fieldId: value});
    return AutoDocumentDraft._(
      schema,
      {...values, fieldId: value},
      sources,
      _pending.difference({fieldId}),
      rejectedFieldIds,
    );
  }

  /// La persona confirma un valor automático tal cual está, uno por uno.
  AutoDocumentDraft confirm(String fieldId) {
    if (!values.containsKey(fieldId)) {
      throw const FormatException('Ese campo no tiene valor que confirmar.');
    }
    return AutoDocumentDraft._(
      schema,
      values,
      sources,
      _pending.difference({fieldId}),
      rejectedFieldIds,
    );
  }

  /// Entrega los valores para el flujo existente de formularios. Falla si
  /// quedan campos automáticos sin revisar o si el rol no es clínico.
  /// Esto NO firma ni finaliza el documento.
  AutoDocumentSubmission submitForReview(FormsAccess access) {
    if (!access.clinical) {
      throw const FormatException('Tu rol no puede preparar este documento.');
    }
    if (!readyForReview) {
      throw FormatException(
        'Revisa ${_pending.length} campo(s) automáticos antes de continuar.',
      );
    }
    validateValues(schema, Map<String, dynamic>.from(values));
    return AutoDocumentSubmission(values, sources, contentHash);
  }
}

class AutoDocumentSubmission {
  const AutoDocumentSubmission(this.values, this.sources, this.contentHash);
  final Map<String, Object?> values;
  final Map<String, String> sources;
  final String contentHash;
}
