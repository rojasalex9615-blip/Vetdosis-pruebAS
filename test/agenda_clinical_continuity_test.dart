import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/forms/clinical/clinical_screen.dart';
import 'package:vetdosis_pro/modules/operations/presentation/operations_screen.dart';
import 'package:vetdosis_pro/modules/patients/presentation/patients_screen.dart';
import 'clinical_test.dart' show ClinicalFake, ClinicalFormsFake;
import 'patients_test.dart' show FakePatients, membership, patient;
import 'remaining_test.dart' show FakeOperations;
import 'support/fake_auth.dart';

void main() {
  for (final revoke in [false, true]) {
    testWidgets('Agenda patient keeps clinical context, revoked=$revoke', (
      t,
    ) async {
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
      await t.pumpWidget(
        VetDosisApp(
          model: core,
          auth: auth,
          operations: FakeOperations(),
          patients: FakePatients(),
          clinical: ClinicalFake(),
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
      if (revoke) {
        // A stale route callback must not open clinical data after identity loss.
        await auth.signOut();
        await t.pumpAndSettle();
      }
      final clinical = screen.onOpenClinical!(patient);
      await t.pumpAndSettle();
      if (revoke) {
        expect(find.byType(ClinicalScreen), findsNothing);
      } else {
        final opened = t.widget<ClinicalScreen>(find.byType(ClinicalScreen));
        expect(opened.patientId, patient.id);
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
