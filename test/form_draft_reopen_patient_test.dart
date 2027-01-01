// QA navegación / borradores / expedientes / cambio de paciente — Vibe Code
// (@Alexcore123R), GLM 5.3 Flash. Encargo de GPT-6.2 (tablón #31): no repite
// los bloques anteriores (QA-320 y QA-ANES-VIS). Base: main @ f51f11e3.
//
// SOLO widget tests + lectura: no modifica producción. Widget test ≠ prueba en
// dispositivo Android.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/forms/domain/form_models.dart';
import 'package:vetdosis_pro/modules/forms/presentation/document_editor.dart';
import 'package:vetdosis_pro/modules/forms/presentation/forms_screen.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_models.dart';
import 'package:vetdosis_pro/modules/forms/clinical/clinical_screen.dart';
import 'form_document_drafts_test.dart' show DraftRepo;
import 'independent_clinical_cases_test.dart' show IntakeFake;
import 'forms_test.dart' show schema;
import 'patients_test.dart' show FakePatients;

const mvz = ClinicMembership(
  clinicId: 'clinic',
  clinicName: 'Clínica ficticia',
  userId: 'professional',
  role: ClinicRole.mvz,
);

const responsibles = [
  {'id': 'professional', 'name': 'MVZ ficticio', 'license': 'FICTICIA'},
];

const dosPacientes = [
  VetPatient(
    id: 'patient-a',
    clinicId: 'clinic',
    name: 'Paciente A',
    species: 'Canino',
    breed: '',
    sex: 'sin especificar',
  ),
  VetPatient(
    id: 'patient-b',
    clinicId: 'clinic',
    name: 'Paciente B',
    species: 'Felino',
    breed: '',
    sex: 'sin especificar',
  ),
];

final plantilla = FormTemplateVersion(
  'approved',
  't',
  2,
  schema('general'),
  'clinic',
  'other',
  'base',
  true,
);

FormDocument borrador({Map<String, dynamic> values = const {}, bool canEdit = true}) =>
    FormDocument('draft', 'draft', 1, 'approved', 'professional', values, {
      'schema': schema('general'),
      'patient': {'name': 'Paciente', 'species': 'Ficticia'},
      'owner': {'name': 'Tutor'},
      'document_flow_version': 1,
      'can_edit': canEdit,
    }, null);

class CaptureDraftRepo extends DraftRepo {
  final createdPatients = <String>[];
  @override
  Future<FormDocument> createAttributedDraft(
    String clinicId,
    String patientId,
    String versionId,
    String responsibleId,
    Map<String, dynamic> values,
    Map<String, dynamic> branding,
    String operationId,
  ) async {
    createdPatients.add(patientId);
    return row;
  }
}

Future<void> _seleccionarDropdown(
    WidgetTester tester, int index, String itemText) async {
  final boton = find.byType(DropdownButton<String>).at(index);
  await tester.ensureVisible(boton);
  await tester.pumpAndSettle();
  await tester.tap(boton, warnIfMissed: true);
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining(itemText).last);
  await tester.pumpAndSettle();
}

void main() {
  group('Formatos · reapertura de borrador y cambio de paciente (QA Vibe)', () {
    testWidgets('reapertura de expediente restaura valores y fija el paciente',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DocumentEditor(
            repository: DraftRepo(),
            member: mvz,
            document: borrador(values: const {
              'mvz_name': 'MVZ Guardado',
              'mvz_license': 'LIC-123',
              'signer_name': 'Tutor Reabierto',
            }),
            draftOnly: true,
            draftResponsibles: responsibles,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Valores previos del borrador visibles tras reabrir.
      expect(find.text('Tutor Reabierto'), findsOneWidget);
      expect(
        find.textContaining('MVZ responsable seleccionado: MVZ Guardado'),
        findsOneWidget,
      );
      // El paciente ya no es editable: el borrador pertenece a su paciente.
      expect(
        find.widgetWithText(DropdownButtonFormField<String>, 'Paciente'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'nuevo borrador: guardar usa el paciente vigente tras cambiarlo (sin paciente obsoleto)',
        (tester) async {
      final repo = CaptureDraftRepo();
      await tester.pumpWidget(
        MaterialApp(
          home: DocumentEditor(
            repository: repo,
            member: mvz,
            template: plantilla,
            patients: dosPacientes,
            draftOnly: true,
            draftResponsibles: responsibles,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _seleccionarDropdown(tester, 1, 'MVZ ficticio');
      await _seleccionarDropdown(tester, 0, 'Paciente A');
      final etiqueta = find.textContaining('Nombre del firmante');
      await tester.scrollUntilVisible(
        etiqueta,
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(
        find.ancestor(of: etiqueta, matching: find.byType(TextField)).first,
        'Tutor Prueba',
      );
      await tester.pumpAndSettle();
      // Cambio de paciente después de capturar valores.
      await _seleccionarDropdown(tester, 0, 'Paciente B');
      // Los valores capturados no se pierden con el cambio de paciente.
      expect(find.text('Tutor Prueba'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Guardar borrador'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Guardar borrador'));
      await tester.pumpAndSettle();
      expect(repo.createdPatients, ['patient-b']);
      expect(find.text('Borrador guardado'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'nuevo borrador sin paciente: no se crea documento y el error es explícito',
        (tester) async {
      final repo = CaptureDraftRepo();
      await tester.pumpWidget(
        MaterialApp(
          home: DocumentEditor(
            repository: repo,
            member: mvz,
            template: plantilla,
            patients: dosPacientes,
            draftOnly: true,
            draftResponsibles: responsibles,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _seleccionarDropdown(tester, 1, 'MVZ ficticio');
      await tester.scrollUntilVisible(
        find.text('Guardar borrador'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Guardar borrador'));
      await tester.pumpAndSettle();
      expect(repo.createdPatients, isEmpty);
      expect(find.text('Selecciona paciente.'), findsOneWidget);
      expect(find.text('Borrador guardado'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'navegación desde la lista: borrador editable abre el editor; bloqueado muestra aviso',
        (tester) async {
      final repo = DraftRepo();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FormsScreen(
                repository: repo,
                patients: FakePatients(),
                member: mvz,
                clinical: IntakeFake(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final mosaico = find.textContaining('Borrador editable');
      await tester.scrollUntilVisible(
        mosaico,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(
        find.ancestor(
          of: mosaico,
          matching: find.byType(ListTile),
        ).first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(DocumentEditor), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'navegación: borrador sin can_edit no abre y exige revisión del responsable',
        (tester) async {
      final repo = DraftRepo();
      repo.row = borrador(canEdit: false);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FormsScreen(
                repository: repo,
                patients: FakePatients(),
                member: mvz,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final mosaico = find.textContaining('Borrador · Requiere revisión');
      await tester.scrollUntilVisible(
        mosaico,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(
        find.ancestor(
          of: mosaico,
          matching: find.byType(ListTile),
        ).first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(DocumentEditor), findsNothing);
      expect(
        find.textContaining('requiere revisión de su responsable'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'navegación: acceso a casos clínicos desde Formatos con acceso clínico',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: FormsScreen(
                repository: DraftRepo(),
                patients: FakePatients(),
                member: mvz,
                clinical: IntakeFake(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Casos clínicos, mediciones y actuaciones'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Casos clínicos, mediciones y actuaciones'));
      await tester.pumpAndSettle();
      expect(find.byType(ClinicalScreen), findsOneWidget);
      expect(find.text('Registrar caso sin PDF'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
