import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/forms/domain/auto_document_draft.dart';
import 'package:vetdosis_pro/modules/forms/domain/form_models.dart';

const _p = 'paciente-1', _c = 'clinica-1';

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
  'options': ?options,
};

Map<String, dynamic> _schema() => {
  'type': 'general',
  'title': 'Consentimiento general',
  'fields': [
    _field('patient', 'binding', locked: true),
    _field('signature', 'signature', locked: true),
    _field('mvz_name', 'text', locked: true),
    _field('internal_note', 'text', locked: true),
    _field('weight', 'number'),
    _field('species', 'single', options: ['Perro', 'Gato']),
    _field('allergies', 'multiple', options: ['Penicilina', 'Látex']),
    _field('notes', 'text'),
  ],
};

AutoFieldSuggestion _s(
  String id,
  Object? value, {
  String source = 'Expediente del paciente',
  String patient = _p,
  String clinic = _c,
}) => AutoFieldSuggestion(
  id,
  value,
  source,
  patientId: patient,
  clinicId: clinic,
);

List<AutoFieldSuggestion> _suggestions() => [
  _s('weight', '12.5'),
  _s('species', 'Perro'),
  _s('notes', 'Ayuno de 8 h', source: 'Hospitalización'),
];

AutoDocumentDraft _draft([List<AutoFieldSuggestion>? s]) =>
    AutoDocumentDraft.build(
      _schema(),
      s ?? _suggestions(),
      patientId: _p,
      clinicId: _c,
    );

void main() {
  const mvz = FormsAccess(ClinicRole.mvz);

  test('las sugerencias válidas entran como pendientes con su origen', () {
    final draft = _draft();
    expect(draft.values, {
      'weight': '12.5',
      'species': 'Perro',
      'notes': 'Ayuno de 8 h',
    });
    expect(draft.trace['notes']!.source, 'Hospitalización');
    expect(draft.trace['weight']!.status, ReviewStatus.auto);
    expect(draft.sources['weight'], 'Expediente del paciente');
    expect(draft.pendingFieldIds, ['notes', 'species', 'weight']);
    expect(draft.readyForReview, isFalse);
    expect(draft.rejectedFieldIds, isEmpty);
  });

  test('nunca rellena protegidos, locked, vinculación, firma ni ajenos', () {
    final draft = _draft([
      _s('patient', 'otro-paciente'),
      _s('signature', 'firma'),
      _s('mvz_name', 'Dr. Inventado'),
      _s('internal_note', 'texto en campo bloqueado'),
      _s('no_existe', 'dato'),
      _s('notes', 'Nota válida'),
    ]);
    expect(draft.values.keys, ['notes']);
    expect(
      draft.rejectedFieldIds,
      containsAll([
        'patient',
        'signature',
        'mvz_name',
        'internal_note',
        'no_existe',
      ]),
    );
  });

  test('una sugerencia inválida se descarta sin tumbar las demás', () {
    final draft = _draft([
      _s('weight', 'abc'),
      _s('species', 'Hámster'),
      _s('notes', 'Nota válida'),
    ]);
    expect(draft.values.keys, ['notes']);
    expect(draft.rejectedFieldIds, ['weight', 'species']);
  });

  test('vacíos, origen vacío o duplicados no se aceptan', () {
    final draft = _draft([
      _s('notes', '   '),
      _s('weight', '10', source: ''),
      _s('species', 'Gato'),
      _s('species', 'Perro', source: 'Otra fuente'),
    ]);
    expect(draft.values, {'species': 'Gato'});
    expect(draft.rejectedFieldIds, ['weight', 'species']);
  });

  test('sugerencias de otro paciente o de otra clínica se descartan', () {
    final draft = _draft([
      _s('weight', '9', patient: 'paciente-2'),
      _s('species', 'Gato', clinic: 'clinica-2'),
      _s('notes', 'Nota del paciente correcto'),
    ]);
    expect(draft.values.keys, ['notes']);
    expect(draft.rejectedFieldIds, ['weight', 'species']);
  });

  test('construir exige paciente y clínica', () {
    expect(
      () => AutoDocumentDraft.build(
        _schema(),
        const [],
        patientId: ' ',
        clinicId: _c,
      ),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => AutoDocumentDraft.build(
        _schema(),
        const [],
        patientId: _p,
        clinicId: '',
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('no se puede enviar a revisión con campos automáticos pendientes', () {
    expect(
      () => _draft().submitForReview(mvz, patientId: _p, clinicId: _c),
      throwsA(isA<FormatException>()),
    );
  });

  test('confirmar campo por campo habilita el envío y deja rastro', () {
    var draft = _draft();
    for (final id in draft.pendingFieldIds) {
      draft = draft.confirm(id);
    }
    expect(draft.readyForReview, isTrue);
    expect(draft.trace['weight']!.status, ReviewStatus.confirmed);
    final submission = draft.submitForReview(mvz, patientId: _p, clinicId: _c);
    expect(submission.values['weight'], '12.5');
    expect(submission.trace['notes']!.source, 'Hospitalización');
    expect(submission.trace['notes']!.status, ReviewStatus.confirmed);
    expect(submission.contentHash, draft.contentHash);
    expect(submission.schemaHash, draft.schemaHash);
    expect(submission.patientId, _p);
    expect(submission.clinicId, _c);
  });

  test('editar valida, queda como editado y cambia la huella', () {
    var draft = _draft();
    final before = draft.contentHash;
    draft = draft.edit('weight', '13');
    expect(draft.values['weight'], '13');
    expect(draft.trace['weight']!.status, ReviewStatus.edited);
    expect(draft.trace['weight']!.source, 'Expediente del paciente');
    expect(draft.pendingFieldIds, ['notes', 'species']);
    expect(draft.contentHash, isNot(before));
  });

  test('editar un campo sin sugerencia lo registra como edición manual', () {
    final draft = _draft().edit('allergies', ['Látex']);
    expect(draft.values['allergies'], ['Látex']);
    expect(draft.trace['allergies']!.status, ReviewStatus.edited);
    expect(draft.trace['allergies']!.source, 'Edición manual');
  });

  test('edición inválida o a campo protegido/locked falla sin revisar nada', () {
    final draft = _draft();
    expect(() => draft.edit('weight', 'abc'), throwsA(isA<FormatException>()));
    for (final id in ['signature', 'mvz_name', 'internal_note', 'patient']) {
      expect(() => draft.edit(id, 'x'), throwsA(isA<FormatException>()));
    }
    expect(draft.pendingFieldIds.length, 3);
  });

  test('confirmar un campo sin valor automático falla', () {
    final draft = _draft();
    expect(() => draft.confirm('patient'), throwsA(isA<FormatException>()));
    expect(() => draft.confirm('nada'), throwsA(isA<FormatException>()));
  });

  test('la huella no depende del orden de las sugerencias', () {
    expect(
      _draft().contentHash,
      _draft(_suggestions().reversed.toList()).contentHash,
    );
  });

  test('inmutabilidad profunda: listas, esquema y borrador original', () {
    final original = ['Penicilina'];
    final schema = _schema();
    final draft = AutoDocumentDraft.build(
      schema,
      [_s('allergies', original)],
      patientId: _p,
      clinicId: _c,
    );
    original.add('Látex');
    (schema['fields'] as List).clear();
    expect(draft.values['allergies'], ['Penicilina']);
    expect(
      () => (draft.values['allergies'] as List).add('Látex'),
      throwsUnsupportedError,
    );
    expect(() => draft.values['weight'] = '1', throwsUnsupportedError);
    expect(
      () => draft.trace['weight'] = const ReviewEntry(
        ReviewStatus.confirmed,
        'x',
      ),
      throwsUnsupportedError,
    );
    // El esquema interno sigue intacto: se puede editar un campo válido.
    expect(draft.edit('notes', 'ok').values['notes'], 'ok');
    // Operar no altera el borrador original.
    draft.edit('allergies', ['Látex']);
    draft.confirm('allergies');
    expect(draft.values['allergies'], ['Penicilina']);
    expect(draft.trace['allergies']!.status, ReviewStatus.auto);
  });

  test('solo roles clínicos pueden enviar a revisión', () {
    var draft = _draft();
    for (final id in draft.pendingFieldIds) {
      draft = draft.confirm(id);
    }
    for (final role in [
      ClinicRole.recepcion,
      ClinicRole.estilista,
      ClinicRole.revisor,
    ]) {
      expect(
        () => draft.submitForReview(
          FormsAccess(role),
          patientId: _p,
          clinicId: _c,
        ),
        throwsA(isA<FormatException>()),
        reason: role.name,
      );
    }
    for (final role in [
      ClinicRole.admin,
      ClinicRole.mvz,
      ClinicRole.auxiliar,
    ]) {
      expect(
        draft
            .submitForReview(FormsAccess(role), patientId: _p, clinicId: _c)
            .values,
        isNotEmpty,
        reason: role.name,
      );
    }
  });

  test('enviar falla si cambió el paciente o la clínica', () {
    var draft = _draft();
    for (final id in draft.pendingFieldIds) {
      draft = draft.confirm(id);
    }
    expect(
      () => draft.submitForReview(mvz, patientId: 'paciente-2', clinicId: _c),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => draft.submitForReview(mvz, patientId: _p, clinicId: 'clinica-2'),
      throwsA(isA<FormatException>()),
    );
  });

  test('la huella distingue esquema, contexto y procedencia', () {
    final draft = _draft([_s('weight', '12.5')]);
    final otherSchema = _schema()..['title'] = 'Otra plantilla';
    final other = AutoDocumentDraft.build(
      otherSchema,
      [_s('weight', '12.5')],
      patientId: _p,
      clinicId: _c,
    );
    expect(other.schemaHash, isNot(draft.schemaHash));
    expect(other.contentHash, isNot(draft.contentHash));
    final otherPatient = AutoDocumentDraft.build(
      _schema(),
      [_s('weight', '12.5', patient: 'paciente-2')],
      patientId: 'paciente-2',
      clinicId: _c,
    );
    expect(otherPatient.contentHash, isNot(draft.contentHash));
    final otherClinic = AutoDocumentDraft.build(
      _schema(),
      [_s('weight', '12.5', clinic: 'clinica-2')],
      patientId: _p,
      clinicId: 'clinica-2',
    );
    expect(otherClinic.contentHash, isNot(draft.contentHash));
    final otherSource = _draft([_s('weight', '12.5', source: 'Otra fuente')]);
    expect(otherSource.contentHash, isNot(draft.contentHash));
    expect(draft.confirm('weight').contentHash, isNot(draft.contentHash));
  });

  test('la entrega conserva el esquema y los valores congelados', () {
    final schema = _schema();
    final original = ['Látex'];
    final draft = AutoDocumentDraft.build(
      schema,
      [_s('allergies', original)],
      patientId: _p,
      clinicId: _c,
    ).confirm('allergies');
    final hash = draft.contentHash;
    final schemaHash = draft.schemaHash;
    final fields = schema['fields'] as List;
    final allergyField = fields.cast<Map>().firstWhere(
      (field) => field['id'] == 'allergies',
    );
    (allergyField['options'] as List).clear();
    allergyField['type'] = 'number';
    original.add('Penicilina');
    final submission = draft.submitForReview(mvz, patientId: _p, clinicId: _c);
    expect(submission.contentHash, hash);
    expect(submission.schemaHash, schemaHash);
    expect(submission.values['allergies'], ['Látex']);
    expect(
      () => (submission.values['allergies'] as List).add('Penicilina'),
      throwsUnsupportedError,
    );
  });

  group('refresh de sugerencias', () {
    test('campo nuevo entra pendiente y lo ya revisado no se toca', () {
      var draft = _draft().confirm('weight');
      draft = draft.refresh([_s('allergies', ['Látex'])]);
      expect(draft.trace['allergies']!.status, ReviewStatus.auto);
      expect(draft.trace['weight']!.status, ReviewStatus.confirmed);
      expect(draft.values['weight'], '12.5');
    });

    test('mismo valor conserva la confirmación', () {
      final draft = _draft().confirm('weight').refresh([_s('weight', '12.5')]);
      expect(draft.trace['weight']!.status, ReviewStatus.confirmed);
    });

    test('valor distinto reemplaza y vuelve a pendiente', () {
      final draft = _draft()
          .confirm('weight')
          .refresh([_s('weight', '14', source: 'Hospitalización')]);
      expect(draft.values['weight'], '14');
      expect(draft.trace['weight']!.status, ReviewStatus.auto);
      expect(draft.trace['weight']!.source, 'Hospitalización');
      expect(draft.pendingFieldIds, contains('weight'));
    });

    test('la edición de la persona gana sobre la sugerencia nueva', () {
      final draft = _draft().edit('weight', '13').refresh([_s('weight', '99')]);
      expect(draft.values['weight'], '13');
      expect(draft.trace['weight']!.status, ReviewStatus.edited);
    });

    test('sugerencias de otro contexto o inválidas no entran al refrescar', () {
      final draft = _draft().refresh([
        _s('notes', 'cambio', patient: 'paciente-2'),
        _s('weight', 'abc'),
      ]);
      expect(draft.values['notes'], 'Ayuno de 8 h');
      expect(draft.values['weight'], '12.5');
      expect(draft.rejectedFieldIds, containsAll(['notes', 'weight']));
    });
  });
}
