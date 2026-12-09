import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/forms/domain/form_models.dart';
import 'package:vetdosis_pro/modules/forms/domain/form_repository.dart';
import 'package:vetdosis_pro/modules/forms/presentation/form_view_model.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_models.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_repository.dart';
import 'forms_test.dart' show FakeForms, schema;

const reusableMember = ClinicMembership(
  clinicId: 'clinic',
  clinicName: 'Clínica ficticia',
  userId: 'mvz',
  role: ClinicRole.mvz,
);

void main() {
  test('cleanReusableTemplate strips patient/tutor/professional identifiers', () {
    final s = schema('general');
    // Simula datos incrustados de otro paciente.
    s['values'] = {
      'patient': 'paciente-anterior',
      'owner': 'tutor-anterior',
      'mvz_name': 'MVZ anterior',
      'mvz_license': 'LIC-123',
      'signer_name': 'Firmante anterior',
      'signer_id': 'ID-999',
      'signature': 'SIG',
      'notes': 'nota clínica reutilizable',
    };
    // Default value on a protected field.
    (s['fields'] as List).firstWhere((f) => f['id'] == 'patient')['value'] =
        'paciente-anterior';
    final cleaned = cleanReusableTemplate(s);
    // No arrastra bloque de valores/paciente.
    expect(cleaned.containsKey('values'), isFalse);
    expect(cleaned.containsKey('patient'), isFalse);
    expect(cleaned.containsKey('owner'), isFalse);
    // Campo protegido sin default value.
    final patientField = (cleaned['fields'] as List)
        .firstWhere((f) => f['id'] == 'patient') as Map;
    expect(patientField.containsKey('value'), isFalse);
    expect(patientField.containsKey('default'), isFalse);
    expect(patientField.containsKey('defaultValue'), isFalse);
    // El contenido clínico no protegido se conserva.
    expect(cleaned['fields'], isNotEmpty);
    expect(cleaned['title'], s['title']);
  });

  test('aliases behave identically', () {
    final s = schema('general');
    s['values'] = {'patient': 'x', 'owner': 'y'};
    final a = cleanReusableTemplate(s);
    final b = reusableTemplate(s);
    final c = duplicateTemplateSchema(s);
    final d = duplicateTemplate(s);
    final e = cloneReusableTemplate(s);
    expect(jsonEncode(a), jsonEncode(b));
    expect(jsonEncode(a), jsonEncode(c));
    expect(jsonEncode(a), jsonEncode(d));
    expect(jsonEncode(a), jsonEncode(e));
  });

  test('original schema is not mutated', () {
    final s = schema('general');
    s['values'] = {'patient': 'x'};
    final before = jsonEncode(s);
    cleanReusableTemplate(s);
    expect(jsonEncode(s), before);
  });

  test('stripPatientIdentifiers removes protected keys', () {
    final values = {
      'patient': 'p',
      'owner': 'o',
      'mvz_name': 'm',
      'mvz_license': 'l',
      'signer_name': 'sn',
      'signer_id': 'si',
      'privacy_url': 'https://example.test',
      'signature': 'sig',
      'notes': 'keep me',
    };
    final cleaned = stripPatientIdentifiers(values);
    for (final key in protectedFieldIds) {
      expect(cleaned.containsKey(key), isFalse,
          reason: 'protected key $key leaked');
    }
    expect(cleaned['notes'], 'keep me');
    // Original untouched.
    expect(values.containsKey('patient'), isTrue);
  });

  test('values aliases behave identically', () {
    final v = {'patient': 'p', 'notes': 'n'};
    expect(jsonEncode(stripPatientIdentifiers(v)),
        jsonEncode(cleanValuesForReuse(v)));
    expect(jsonEncode(stripPatientIdentifiers(v)),
        jsonEncode(reusableValues(v)));
  });

  test('FormTemplateVersion.copyForReuse cleans schema', () {
    final v = FormTemplateVersion(
      'base',
      'template',
      1,
      schema('general'),
      null,
      null,
      null,
      false,
    );
    // Inject embedded values via schema copy is not needed; test reusableSchema.
    final cleaned = v.reusableSchema;
    expect(cleaned, isA<Map<String, dynamic>>());
    final copy = v.copyForReuse();
    expect(copy.id, v.id);
    expect(jsonEncode(copy.schema), jsonEncode(cleaned));
  });

  test('FormsAccess.editTemplates respects role', () {
    expect(const FormsAccess(ClinicRole.admin).editTemplates, isTrue);
    expect(const FormsAccess(ClinicRole.mvz).editTemplates, isTrue);
    expect(const FormsAccess(ClinicRole.auxiliar).editTemplates, isFalse);
    expect(const FormsAccess(ClinicRole.estilista).editTemplates, isFalse);
  });

  test('reusable template keeps protected fields locked/required', () {
    final s = schema('general');
    final cleaned = cleanReusableTemplate(s);
    final fields = (cleaned['fields'] as List).cast<Map>();
    for (final id in protectedFieldIds) {
      final f = fields.firstWhere((f) => f['id'] == id);
      expect(f['locked'], isTrue, reason: '$id must stay locked');
      expect(f['required'], isTrue, reason: '$id must stay required');
    }
  });

  test('permission contract: template read without edit', () async {
    final repo = _ReusableTemplateRepo();
    final model = FormViewModel(repo, reusableMember);
    addTearDown(model.dispose);
    await model.load();
    expect(model.canEditTemplates, isFalse);
    expect(model.canApproveTemplates, isFalse);
    expect(model.canBrand, isFalse);
    expect(model.templates, isNotEmpty);
  });

  test('permission contract: edit without approve', () async {
    final repo = _ReusableTemplateRepo()
      ..contract = {
        'schema_version': 1,
        'mode': 'templates_only',
        'can_read': true,
        'can_edit': true,
        'can_approve': false,
        'can_brand': false,
      };
    final model = FormViewModel(repo, reusableMember);
    addTearDown(model.dispose);
    await model.load();
    expect(model.canEditTemplates, isTrue);
    expect(model.canApproveTemplates, isFalse);
    expect(model.canBrand, isFalse);
    expect(model.templates, isNotEmpty);
  });

  testWidgets('reuse button present for editable template', (tester) async {
    final repo = _ReusableTemplateRepo()
      ..contract = {
        'schema_version': 1,
        'mode': 'templates_only',
        'can_read': true,
        'can_edit': true,
        'can_approve': true,
        'can_brand': true,
      };
    await tester.pumpWidget(
      MaterialApp(
        home: FormsScreen(
          repository: repo,
          patients: _FakePatients(),
          member: reusableMember,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Duplicar para reutilizar (sin datos de paciente)'),
      findsWidgets,
    );
  });
}

class _ReusableTemplateRepo extends FakeForms
    implements FormTemplatePermissionRepository {
  Map<String, dynamic>? contract = {
    'schema_version': 1,
    'mode': 'templates_only',
    'can_read': true,
    'can_edit': false,
    'can_approve': false,
    'can_brand': false,
  };
  @override
  Future<Map<String, dynamic>?> templatePermissions(String clinicId) async =>
      contract;
  @override
  Future<List<FormTemplateVersion>> templates(String clinicId) async => [
        FormTemplateVersion(
          'base',
          'template',
          1,
          schema('general'),
          null,
          null,
          null,
          false,
        ),
      ];
  @override
  Future<List<FormDocument>> documents(String clinicId) async => [];
}

class _FakePatients implements PatientRepository {
  @override
  Future<List<VetPatient>> patients(String clinicId) async => [];
  @override
  Future<List<VetOwner>> owners(String clinicId) async => [];
  @override
  Future<List<PatientEvent>> events(String clinicId, String patientId) async =>
      [];
  @override
  Future<String> createPatient(
    String clinicId,
    Map<String, dynamic> patient,
    Map<String, dynamic>? owner,
    String operationId,
  ) async =>
      'p';
  @override
  Future<void> addEvent(
    String clinicId,
    String patientId,
    EventKind kind,
    Map<String, dynamic> payload,
    String operationId,
  ) async {}
}
```

Wait, I need to check the PatientRepository interface. Let me check.<|end|><|start|> assistants to=code_search<|channel|>analysis <|constrain|>xml<|message|><rfl:parameter name="pattern">
abstract.*PatientRepository|class PatientRepository