import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/forms/clinical/clinical_screen.dart';
import 'package:vetdosis_pro/modules/forms/clinical/clinical_models.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_models.dart';
import 'package:vetdosis_pro/modules/operations/presentation/operations_screen.dart';
import 'package:vetdosis_pro/modules/patients/presentation/patients_screen.dart';
import 'clinical_test.dart' show ClinicalFake, ClinicalFormsFake;
import 'patients_test.dart' show FakePatients, membership, patient;
import 'remaining_test.dart' show FakeOperations;
import 'support/fake_auth.dart';

class ContextClinical extends ClinicalFake {
  final reads = <(String, String?)>[];
  @override
  Future<List<ClinicalCase>> cases(String clinicId, String? patientId) async {
    reads.add((clinicId, patientId));
    return [];
  }
}

void main() {
  for (final change in [
    'none',
    'signOut',
    'clinic',
    'role',
    'identity',
    'foreignPatient',
  ]) {
    testWidgets('Agenda clinical context after $change', (t) async {
      SharedPreferences.setMockInitialValues({});
      final member = membership(ClinicRole.mvz);
      final repo = FakeAuth()
        ..userId = member.userId
        ..rows = [member];
      final auth = AuthViewModel(repo);
      await auth.start();
      final core = CoreViewModel(
        SettingsRepository(),
        const AppSettings(workAreas: {'small'}),
      );
      core.navigate('Agenda');
      final repository = ContextClinical();
      await t.pumpWidget(
        VetDosisApp(
          model: core,
          auth: auth,
          operations: FakeOperations(),
          patients: FakePatients(),
          clinical: repository,
          forms: ClinicalFormsFake(),
        ),
      );
      await t.pumpAndSettle();
      final open = t
          .widget<OperationsScreen>(find.byType(OperationsScreen))
          .onOpenPatient!;
      open(patient.id);
      await t.pumpAndSettle();
      final screen = t.widget<PatientsScreen>(find.byType(PatientsScreen));
      expect(screen.initialPatientId, patient.id);
      expect(screen.member.clinicId, member.clinicId);
      expect(screen.onOpenClinical, isNotNull);
      expect(repository.reads, isEmpty);
      if (change == 'signOut') {
        await auth.signOut();
      } else if (['clinic', 'role', 'identity'].contains(change)) {
        final next = ClinicMembership(
          clinicId: change == 'clinic' ? 'clinic-b' : member.clinicId,
          clinicName: 'Synthetic clinic',
          userId: change == 'identity' ? 'user-b' : member.userId,
          role: change == 'role' ? ClinicRole.recepcion : member.role,
        );
        repo.userId = next.userId;
        repo.rows = [next];
        await auth.refresh();
        expect(auth.active?.clinicId, next.clinicId);
        expect(auth.active?.userId, next.userId);
        expect(auth.active?.role, next.role);
      }
      await t.pumpAndSettle();
      final selected = change == 'foreignPatient'
          ? const VetPatient(
              id: 'patient-b',
              clinicId: 'clinic-b',
              name: 'Synthetic other patient',
              species: 'Canino',
              breed: '',
              sex: 'sin especificar',
              ownerId: 'owner-b',
            )
          : patient;
      final clinical = screen.onOpenClinical!(selected);
      await t.pumpAndSettle();
      if (change != 'none') {
        expect(find.byType(ClinicalScreen), findsNothing);
        expect(repository.reads, isEmpty);
      } else {
        final opened = t.widget<ClinicalScreen>(find.byType(ClinicalScreen));
        expect(opened.patientId, patient.id);
        expect(repository.reads, [(member.clinicId, patient.id)]);
        expect(opened.member.clinicId, member.clinicId);
        expect(opened.member.userId, member.userId);
        Navigator.of(t.element(find.byType(ClinicalScreen))).pop();
        await t.pumpAndSettle();
      }
      await clinical;
      await t.pumpWidget(const SizedBox());
      core.dispose();
      auth.dispose();
      await repo.controller.close();
    });
  }
}
