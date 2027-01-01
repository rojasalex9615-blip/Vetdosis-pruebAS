import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/forms/domain/form_models.dart';
import 'package:vetdosis_pro/modules/forms/presentation/document_editor.dart';
import 'package:vetdosis_pro/modules/forms/presentation/forms_screen.dart';
import 'form_draft_reopen_patient_test.dart';
import 'forms_test.dart' show schema;
import 'patients_test.dart' show FakePatients;

class _Records extends CaptureDraftRepo {
  @override
  Future<Map<String, dynamic>> branding(String clinicId) async => {};
  @override
  Future<List<FormTemplateVersion>> templates(String clinicId) async => [
    plantilla,
  ];
  @override
  Future<List<FormDocument>> documents(String clinicId) async => [
    for (final id in ['patient-a', 'patient-b', null])
      FormDocument('doc-$id', 'draft', 1, 'approved', 'professional', {}, {
        'schema': {...schema('general'), 'title': 'Documento $id'},
        'patient': {'id': id, 'name': 'Mismo nombre'},
        'can_edit': true,
      }, null),
  ];
}

void main() {
  testWidgets(
    'El expediente filtra por ID y crea el borrador para el paciente vinculado',
    (t) async {
      final repo = _Records();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FormsScreen(
                repository: repo,
                patients: FakePatients(),
                member: mvz,
                patient: dosPacientes.first,
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Documento patient-a'), findsOneWidget);
      expect(find.text('Documento patient-b'), findsNothing);
      expect(find.text('Documento null'), findsNothing);
      expect(find.text('Configurar formatos de la clínica'), findsNothing);
      Future<void> tap(Finder finder) async {
        await t.ensureVisible(finder);
        await t.pumpAndSettle();
        await t.tap(finder);
        await t.pumpAndSettle();
      }

      await tap(find.text('Consentimiento general'));
      expect(find.text('Expediente vinculado · Canino'), findsOneWidget);
      await tap(find.byType(DropdownButton<String>).first);
      await t.tap(find.textContaining('MVZ ficticio').last);
      await t.pumpAndSettle();
      await tap(find.text('Guardar borrador'));
      expect(repo.createdPatients, ['patient-a']);
    },
  );
  testWidgets(
    'Las ocho plantillas ofrecen captura digital en el expediente a 360 dp',
    (t) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (final type in formTypes.keys) {
        final data = validateTemplate(schema(type));
        await t.pumpWidget(
          MaterialApp(
            home: DocumentEditor(
              key: ValueKey(type),
              repository: _Records(),
              member: mvz,
              linkedPatient: dosPacientes.first,
              template: FormTemplateVersion(
                'approved',
                't',
                1,
                data,
                'clinic',
                'other',
                'base',
                true,
              ),
              draftOnly: true,
              draftResponsibles: responsibles,
            ),
          ),
        );
        await t.pumpAndSettle();
        expect(find.text(data['title']), findsOneWidget);
        expect(find.text('Guardar borrador'), findsOneWidget);
        expect(find.byType(TextField), findsWidgets);
        expect(t.takeException(), isNull, reason: type);
      }
    },
  );
}
