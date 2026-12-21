import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/forms/clinical/clinical_models.dart';
import 'package:vetdosis_pro/modules/prescribing/presentation/prescribing_screen.dart';
import 'forms_test.dart' show FakeForms;
import 'patients_test.dart' show FakePatients, patient;
import 'prescribing_test.dart' show RxClinicalFake, RxFake;
import 'support/fake_auth.dart';

class GroupICases extends RxClinicalFake {
  final List<(String, String?)> reads = [];

  @override
  Future<List<ClinicalCase>> cases(String clinicId, String? patientId) async {
    reads.add((clinicId, patientId));
    return [
      ClinicalCase({
        'id': 'same',
        'patient_id': patient.id,
        'patient_name': 'Paciente de la ficha',
        'title': 'Caso de QA',
      }),
      ClinicalCase({
        'id': 'other',
        'patient_id': 'another',
        'patient_name': 'Paciente fuera de la ficha',
        'title': 'No mostrar',
      }),
    ];
  }
}

class GroupIRx extends RxFake {
  int writes = 0;

  @override
  Future<dynamic> write(String command, Map<String, dynamic> args) async {
    writes++;
    return null;
  }
}

Future<void> press(WidgetTester t, Finder finder) async {
  await t.ensureVisible(finder);
  await t.tap(finder);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
    'expediente opens medication scoped to its patient; guide is read-only',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final authRepo = FakeAuth()
        ..rows = [
          const ClinicMembership(
            clinicId: 'a',
            clinicName: 'Clínica QA',
            userId: 'user-a',
            role: ClinicRole.mvz,
          ),
        ];
      final auth = AuthViewModel(authRepo);
      await auth.start();
      final core = CoreViewModel(SettingsRepository(), const AppSettings());
      core.navigate('Pacientes');
      final rx = GroupIRx();
      final clinical = GroupICases();
      await t.pumpWidget(
        VetDosisApp(
          model: core,
          auth: auth,
          patients: FakePatients(),
          clinical: clinical,
          forms: FakeForms(),
          prescribing: rx,
        ),
      );
      await t.pumpAndSettle();
      await press(t, find.text(patient.name));
      await press(t, find.text('Documentos'));
      expect(find.text('Agregar consentimiento'), findsOneWidget);
      await press(t, find.text('Tratamientos'));
      final shortcut = find.text('Registro de medicación / Grupo I');
      for (var i = 0; i < 6 && shortcut.hitTestable().evaluate().isEmpty; i++) {
        await t.dragFrom(const Offset(194, 620), const Offset(0, -350));
        await t.pumpAndSettle();
      }
      expect(shortcut.hitTestable(), findsOneWidget);
      await t.tap(shortcut.hitTestable());
      await t.pumpAndSettle();
      final screen = t.widget<PrescribingScreen>(
        find.byType(PrescribingScreen),
      );
      expect(screen.patientId, patient.id);
      expect(screen.openFromPatientRecord, isTrue);
      expect(clinical.reads, everyElement(('a', patient.id)));
      expect(find.text('Reportar aplicación realizada'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(
              find.widgetWithText(
                FilledButton,
                'Reportar aplicación realizada',
              ),
            )
            .onPressed,
        isNull,
        reason: 'El atajo no elige un caso ni otorga permisos de registro.',
      );
      await press(t, find.text('Caso del paciente'));
      expect(find.textContaining('Paciente de la ficha'), findsWidgets);
      expect(find.textContaining('Paciente fuera de la ficha'), findsNothing);
      await t.tapAt(const Offset(12, 12));
      await t.pumpAndSettle();
      await press(t, find.text('Campos del formato de Grupo I'));
      expect(find.text('Grupo I · Anexo 5'), findsOneWidget);
      expect(find.textContaining('Referencia no oficial'), findsOneWidget);
      expect(find.textContaining('número de UPP'), findsOneWidget);
      expect(
        find.textContaining('días de tratamiento y retiro'),
        findsOneWidget,
      );
      expect(rx.writes, 0);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
      core.dispose();
      auth.dispose();
      await authRepo.controller.close();
    },
  );
}
