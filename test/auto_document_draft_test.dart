import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/forms/domain/auto_document_draft.dart';
import 'package:vetdosis_pro/modules/forms/domain/form_models.dart';

Map<String, dynamic> _field(
  String id,
  String type, {
  List<String>? options,
  bool locked = false,
}) => {
  'id': id,
  'type': type,
  'label': id,
  'required': false,
  'locked': locked,
  if (options != null) 'options': options,
};

Map<String, dynamic> _schema() => {
  'type': 'general',
  'title': 'Consentimiento general',
  'fields': [
    _field('patient', 'binding', locked: true),
    _field('signature', 'signature', locked: true),
    _field('mvz_name', 'text', locked: true),
    _field('weight', 'number'),
    _field('species', 'single', options: ['Perro', 'Gato']),
    _field('notes', 'text'),
  ],
};

List<AutoFieldSuggestion> _suggestions() => const [
  AutoFieldSuggestion('weight', '12.5', 'Expediente del paciente'),
  AutoFieldSuggestion('species', 'Perro', 'Expediente del paciente'),
  AutoFieldSuggestion('notes', 'Ayuno de 8 h', 'Hospitalización'),
];

void main() {
  test('las sugerencias válidas entran como pendientes con su origen', () {
    final draft = AutoDocumentDraft.build(_schema(), _suggestions());
    expect(draft.values, {
      'weight': '12.5',
      'species': 'Perro',
      'notes': 'Ayuno de 8 h',
    });
    expect(draft.sources['weight'], 'Expediente del paciente');
    expect(draft.pendingFieldIds, ['notes', 'species', 'weight']);
    expect(draft.readyForReview, isFalse);
    expect(draft.rejectedFieldIds, isEmpty);
  });

  test('nunca rellena campos protegidos, de vinculación, firma ni ajenos', () {
    final draft = AutoDocumentDraft.build(_schema(), const [
      AutoFieldSuggestion('patient', 'otro-paciente', 'x'),
      AutoFieldSuggestion('signature', 'firma', 'x'),
      AutoFieldSuggestion('mvz_name', 'Dr. Inventado', 'x'),
      AutoFieldSuggestion('no_existe', 'dato', 'x'),
      AutoFieldSuggestion('notes', 'Nota válida', 'Expediente'),
    ]);
    expect(draft.values.keys, ['notes']);
    expect(
      draft.rejectedFieldIds,
      containsAll(['patient', 'signature', 'mvz_name', 'no_existe']),
    );
  });

  test('una sugerencia inválida se descarta sin tumbar las demás', () {
    final draft = AutoDocumentDraft.build(_schema(), const [
      AutoFieldSuggestion('weight', 'abc', 'Expediente'),
      AutoFieldSuggestion('species', 'Hámster', 'Expediente'),
      AutoFieldSuggestion('notes', 'Nota válida', 'Expediente'),
    ]);
    expect(draft.values.keys, ['notes']);
    expect(draft.rejectedFieldIds, ['weight', 'species']);
  });

  test('valores vacíos, origen vacío o duplicados no se aceptan', () {
    final draft = AutoDocumentDraft.build(_schema(), const [
      AutoFieldSuggestion('notes', '   ', 'Expediente'),
      AutoFieldSuggestion('weight', '10', ''),
      AutoFieldSuggestion('species', 'Gato', 'Expediente'),
      AutoFieldSuggestion('species', 'Perro', 'Otra fuente'),
    ]);
    expect(draft.values, {'species': 'Gato'});
    expect(draft.rejectedFieldIds, ['weight', 'species']);
  });

  test('no se puede enviar a revisión con campos automáticos pendientes', () {
    final draft = AutoDocumentDraft.build(_schema(), _suggestions());
    expect(
      () => draft.submitForReview(const FormsAccess(ClinicRole.mvz)),
      throwsA(isA<FormatException>()),
    );
  });

  test('confirmar campo por campo habilita el envío y conserva valores', () {
    var draft = AutoDocumentDraft.build(_schema(), _suggestions());
    for (final id in draft.pendingFieldIds) {
      draft = draft.confirm(id);
    }
    expect(draft.readyForReview, isTrue);
    final submission = draft.submitForReview(const FormsAccess(ClinicRole.mvz));
    expect(submission.values['weight'], '12.5');
    expect(submission.sources['notes'], 'Hospitalización');
    expect(submission.contentHash, draft.contentHash);
  });

  test('editar valida, cuenta como revisión y cambia la huella', () {
    var draft = AutoDocumentDraft.build(_schema(), _suggestions());
    final before = draft.contentHash;
    draft = draft.edit('weight', '13');
    expect(draft.values['weight'], '13');
    expect(draft.pendingFieldIds, ['notes', 'species']);
    expect(draft.contentHash, isNot(before));
  });

  test('una edición inválida o a campo protegido falla y no revisa nada', () {
    final draft = AutoDocumentDraft.build(_schema(), _suggestions());
    expect(() => draft.edit('weight', 'abc'), throwsA(isA<FormatException>()));
    expect(
      () => draft.edit('signature', 'x'),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => draft.edit('mvz_name', 'x'),
      throwsA(isA<FormatException>()),
    );
    expect(draft.pendingFieldIds.length, 3);
  });

  test('confirmar un campo sin valor automático falla', () {
    final draft = AutoDocumentDraft.build(_schema(), _suggestions());
    expect(() => draft.confirm('patient'), throwsA(isA<FormatException>()));
    expect(() => draft.confirm('nada'), throwsA(isA<FormatException>()));
  });

  test('la huella no depende del orden de las sugerencias', () {
    final a = AutoDocumentDraft.build(_schema(), _suggestions());
    final b = AutoDocumentDraft.build(
      _schema(),
      _suggestions().reversed.toList(),
    );
    expect(a.contentHash, b.contentHash);
  });

  test('el borrador es inmutable: operar no altera el original', () {
    final draft = AutoDocumentDraft.build(_schema(), _suggestions());
    draft.edit('weight', '99');
    draft.confirm('notes');
    expect(draft.values['weight'], '12.5');
    expect(draft.pendingFieldIds.length, 3);
    expect(() => draft.values['weight'] = '1', throwsUnsupportedError);
  });
}
