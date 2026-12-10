import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'form_models.dart';

/// Estado de revisión de un campo del borrador.
/// - [auto]: valor sugerido, aún sin revisar (bloquea el envío).
/// - [edited]: la persona lo escribió o corrigió.
/// - [confirmed]: la persona confirmó el valor sugerido tal cual.
enum ReviewStatus { auto, edited, confirmed }

/// Valor sugerido automáticamente para un campo de una plantilla.
/// [source] es una etiqueta legible del origen (p. ej. "Expediente del
/// paciente"); nunca debe llevar secretos. [patientId] y [clinicId] identifican
/// el contexto de donde salió el dato: si no coinciden con el del borrador, la
/// sugerencia se descarta.
class AutoFieldSuggestion {
  const AutoFieldSuggestion(
    this.fieldId,
    this.value,
    this.source, {
    required this.patientId,
    required this.clinicId,
  });
  final String fieldId, source, patientId, clinicId;
  final Object? value;
}

/// Rastro de revisión de un campo: estado actual y origen.
class ReviewEntry {
  const ReviewEntry(this.status, this.source);
  final ReviewStatus status;
  final String source;
}

Object? _freeze(Object? v) {
  if (v is List) return List<Object?>.unmodifiable(v.map(_freeze));
  if (v is Map) {
    return Map<String, Object?>.unmodifiable({
      for (final e in v.entries) '${e.key}': _freeze(e.value),
    });
  }
  return v;
}

Object? _sorted(Object? v) {
  if (v is List) return v.map(_sorted).toList();
  if (v is Map) {
    final keys = v.keys.map((k) => '$k').toList()..sort();
    return {for (final k in keys) k: _sorted(v[k])};
  }
  return v;
}

String _canon(Object? v) => jsonEncode(_sorted(v));

/// Borrador de documento con campos prellenados que la persona debe revisar.
///
/// Reglas (UX05):
/// - Nunca rellena campos protegidos, `locked`, de vinculación ni de firma.
/// - Cada valor automático queda *pendiente* hasta que se edita o se confirma
///   de forma explícita, campo por campo. No existe "confirmar todo".
/// - Atado a un paciente y una clínica: sugerencias de otro contexto se
///   descartan y el envío falla si el contexto cambió.
/// - No firma, no finaliza y no cambia el estado del documento en servidor:
///   solo produce valores para el flujo existente de `FormDocument`
///   (borrador → revisión → firmado, donde finalizar sigue siendo del MVZ).
/// - Inmutable en profundidad: cada operación devuelve un borrador nuevo y
///   ni el esquema ni los valores comparten referencias con quien llama.
class AutoDocumentDraft {
  AutoDocumentDraft._(
    this.schema,
    this.patientId,
    this.clinicId,
    Map<String, Object?> values,
    Map<String, ReviewEntry> trace,
    List<String> rejected,
  ) : values = Map.unmodifiable(values),
      trace = Map.unmodifiable(trace),
      rejectedFieldIds = List.unmodifiable(rejected);

  final Map<String, dynamic> schema;
  final String patientId, clinicId;

  /// Valores actuales (automáticos, editados o confirmados), congelados.
  final Map<String, Object?> values;

  /// Estado y origen de cada campo que se prellenó o se editó.
  final Map<String, ReviewEntry> trace;

  /// Ids de sugerencias descartadas por no ser seguras, válidas o del mismo
  /// paciente/clínica.
  final List<String> rejectedFieldIds;

  /// Campos automáticos aún sin edición ni confirmación explícita.
  List<String> get pendingFieldIds =>
      ([
        for (final e in trace.entries)
          if (e.value.status == ReviewStatus.auto) e.key,
      ]..sort());
  bool get readyForReview => pendingFieldIds.isEmpty;

  /// Origen de cada campo (compatibilidad con la lectura simple).
  Map<String, String> get sources => {
    for (final e in trace.entries) e.key: e.value.source,
  };

  /// Identidad del esquema congelado, independiente del orden de sus claves.
  String get schemaHash =>
      sha256.convert(utf8.encode(_canon(schema))).toString();

  /// Huella del borrador, no una firma ni una validación del servidor.
  String get contentHash => sha256
      .convert(
        utf8.encode(
          _canon({
            'schemaHash': schemaHash,
            'patientId': patientId,
            'clinicId': clinicId,
            'values': values,
            'trace': {
              for (final e in trace.entries)
                e.key: {
                  'status': e.value.status.name,
                  'source': e.value.source,
                },
            },
          }),
        ),
      )
      .toString();

  static Map<String, dynamic> _copySchema(Map<String, dynamic> schema) =>
      _freeze(jsonDecode(jsonEncode(schema))) as Map<String, dynamic>;

  static Map<String, Map> _fieldsById(Map<String, dynamic> schema) => {
    for (final f in (schema['fields'] as List).cast<Map>())
      f['id'] as String: f,
  };

  static bool _blocked(Map? field, String id) =>
      field == null ||
      protectedFieldIds.contains(id) ||
      field['locked'] == true ||
      ['binding', 'signature'].contains(field['type']);

  /// Construye el borrador para un paciente y clínica concretos. Cada
  /// sugerencia se valida por separado: una inválida se descarta y se
  /// informa en [rejectedFieldIds], sin tumbar el resto. Valores vacíos se
  /// ignoran (no se inventa dato).
  factory AutoDocumentDraft.build(
    Map<String, dynamic> schema,
    List<AutoFieldSuggestion> suggestions, {
    required String patientId,
    required String clinicId,
  }) {
    if (patientId.trim().isEmpty || clinicId.trim().isEmpty) {
      throw const FormatException('Falta el paciente o la clínica.');
    }
    return AutoDocumentDraft._(
      _copySchema(schema),
      patientId,
      clinicId,
      const <String, Object?>{},
      const <String, ReviewEntry>{},
      const <String>[],
    ).refresh(suggestions);
  }

  /// Aplica sugerencias nuevas (p. ej. datos refrescados) sin perder trabajo:
  /// - campo sin valor: entra pendiente;
  /// - campo editado por la persona: su edición gana, no se toca;
  /// - mismo valor que ya hay: se conserva el estado (incluida la confirmación);
  /// - valor distinto en un campo automático o confirmado: se reemplaza y
  ///   vuelve a pendiente, para que se revise de nuevo.
  /// Los campos que no aparecen en [suggestions] no cambian.
  AutoDocumentDraft refresh(List<AutoFieldSuggestion> suggestions) {
    final byId = _fieldsById(schema);
    final nextValues = <String, Object?>{...values};
    final nextTrace = <String, ReviewEntry>{...trace};
    final rejected = [...rejectedFieldIds];
    final seen = <String>{};
    for (final s in suggestions) {
      final value = s.value;
      final empty =
          value == null ||
          (value is String && value.trim().isEmpty) ||
          (value is List && value.isEmpty);
      if (empty) continue;
      if (_blocked(byId[s.fieldId], s.fieldId) ||
          s.source.trim().isEmpty ||
          s.source.length > 100 ||
          s.patientId != patientId ||
          s.clinicId != clinicId ||
          !seen.add(s.fieldId)) {
        rejected.add(s.fieldId);
        continue;
      }
      try {
        validateValues(schema, {s.fieldId: value});
      } on FormatException {
        rejected.add(s.fieldId);
        continue;
      }
      final frozen = _freeze(value);
      final current = nextTrace[s.fieldId];
      if (current?.status == ReviewStatus.edited) continue;
      if (current != null && _canon(nextValues[s.fieldId]) == _canon(frozen)) {
        continue;
      }
      nextValues[s.fieldId] = frozen;
      nextTrace[s.fieldId] = ReviewEntry(ReviewStatus.auto, s.source.trim());
    }
    return AutoDocumentDraft._(
      schema,
      patientId,
      clinicId,
      nextValues,
      nextTrace,
      rejected,
    );
  }

  /// La persona edita un campo: se valida y queda como editado.
  AutoDocumentDraft edit(String fieldId, Object? value) {
    if (_blocked(_fieldsById(schema)[fieldId], fieldId)) {
      throw const FormatException('Campo no editable.');
    }
    validateValues(schema, {fieldId: value});
    return AutoDocumentDraft._(
      schema,
      patientId,
      clinicId,
      {...values, fieldId: _freeze(value)},
      {
        ...trace,
        fieldId: ReviewEntry(
          ReviewStatus.edited,
          trace[fieldId]?.source ?? 'Edición manual',
        ),
      },
      rejectedFieldIds,
    );
  }

  /// La persona confirma un valor automático tal cual está, uno por uno.
  AutoDocumentDraft confirm(String fieldId) {
    final entry = trace[fieldId];
    if (entry == null || !values.containsKey(fieldId)) {
      throw const FormatException('Ese campo no tiene valor que confirmar.');
    }
    if (entry.status != ReviewStatus.auto) return this;
    return AutoDocumentDraft._(
      schema,
      patientId,
      clinicId,
      values,
      {...trace, fieldId: ReviewEntry(ReviewStatus.confirmed, entry.source)},
      rejectedFieldIds,
    );
  }

  /// Entrega los valores para el flujo existente de formularios. Falla si
  /// quedan campos automáticos sin revisar, si el rol no es clínico o si el
  /// paciente/clínica actuales ya no son los del borrador. NO firma ni
  /// finaliza el documento.
  AutoDocumentSubmission submitForReview(
    FormsAccess access, {
    required String patientId,
    required String clinicId,
  }) {
    if (!access.clinical) {
      throw const FormatException('Tu rol no puede preparar este documento.');
    }
    if (patientId != this.patientId || clinicId != this.clinicId) {
      throw const FormatException(
        'El borrador es de otro paciente o clínica. Genera uno nuevo.',
      );
    }
    final pending = pendingFieldIds;
    if (pending.isNotEmpty) {
      throw FormatException(
        'Revisa ${pending.length} campo(s) automáticos antes de continuar.',
      );
    }
    validateValues(schema, Map<String, dynamic>.from(values));
    return AutoDocumentSubmission(
      values,
      trace,
      contentHash,
      schemaHash,
      patientId,
      clinicId,
    );
  }
}

class AutoDocumentSubmission {
  const AutoDocumentSubmission(
    this.values,
    this.trace,
    this.contentHash,
    this.schemaHash,
    this.patientId,
    this.clinicId,
  );
  final Map<String, Object?> values;
  final Map<String, ReviewEntry> trace;
  final String contentHash, schemaHash, patientId, clinicId;
}
