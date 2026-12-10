import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/hospital/data/hospital_draft_store.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_models.dart';
import 'package:vetdosis_pro/modules/hospital/presentation/hospital_screen.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'package:vetdosis_pro/modules/offline/data/local_store.dart';
import 'hospital_care_test.dart' show CareHospital;
import 'hospital_test.dart' show stay, alerts, FakeAlarms;
import 'patients_test.dart' show FakePatients;
import 'resuscitation_recovery_test.dart' show TestCipher;
import 'support/fake_auth.dart' show FakeAuth;
import 'hospital/hospital_pending_test_support.dart' show owner;

void main() {
  test('ordinary navigation and branch selection clear the previous stay', () {
    final model = CoreViewModel(SettingsRepository(), const AppSettings());
    model.navigate('Hospitalización', patientId: 'p', stayId: 's');
    expect(model.activityStayId, 's');
    model.navigate('Agenda');
    expect(model.activityStayId, isNull);
    model.navigate('Hospitalización', patientId: 'p', stayId: 's');
    model.selectBranch(ClinicalBranch.exotic);
    expect(model.activityStayId, isNull);
    model.dispose();
  });

  testWidgets(
    'real drawer source opens only the patient and stay of its draft',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      final db = (await tester.runAsync(
        () => databaseFactoryMemory.openDatabase('hospital-pending-wiring'),
      ))!;
      final local = LocalStore(db);
      final encrypted = ClinicalDraftStore(db, cipher: const TestCipher());
      await tester.runAsync(
        () => HospitalDraftStore(encrypted, owner).save(
          'patient-a',
          'stay-a',
          'care-feeding',
          {'operation': 'o', 'attempted': false},
        ),
      );
      final repository = FakeAuth()..rows = [owner];
      final auth = AuthViewModel(repository, cache: local, syncStore: local);
      await tester.runAsync(auth.start);
      final model = CoreViewModel(SettingsRepository(), const AppSettings());
      final hospital = CareHospital();
      hospital.snapshot = HospitalSnapshot(
        [
          stay(),
          HospitalStay(
            id: 'another-stay',
            clinicId: 'a',
            patientId: 'patient-a',
            patientName: 'Otra estancia sintética',
            species: 'Ficticia',
            cage: 'Box 2',
            admittedAt: DateTime(2026, 12, 1),
            version: 1,
          ),
        ],
        [],
        typedReviews: true,
        reviewTypes: hospital.snapshot.reviewTypes,
        permissions: const {'hospital.read': true, 'hospital.schedule': true},
      );
      final hospitalAlerts = (await tester.runAsync(
        () => alerts(FakeAlarms(supported: false)),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          home: ListenableBuilder(
            listenable: model,
            builder: (_, _) => CoreShell(
              model: model,
              auth: auth,
              hospital: hospital,
              patients: FakePatients(),
              hospitalAlerts: hospitalAlerts,
              clinicRegisterDrafts: encrypted,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Centro de pendientes'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Borrador de alimentación'), findsOneWidget);
      expect(find.text('Estancia: stay-a'), findsOneWidget);
      await tester.ensureVisible(find.text('Abrir apartado'));
      await tester.tap(find.text('Abrir apartado'));
      await tester.pumpAndSettle();
      expect(model.screen, 'Hospitalización');
      expect(model.activityPatientId, 'patient-a');
      expect(model.activityStayId, 'stay-a');
      final screen = tester.widget<HospitalScreen>(find.byType(HospitalScreen));
      expect(screen.initialStayId, 'stay-a');
      expect(screen.draftStore?.member.userId, owner.userId);
      expect(find.textContaining('Otra estancia sintética'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      auth.dispose();
      model.dispose();
      await repository.controller.close();
      await tester.runAsync(db.close);
    },
  );
}
