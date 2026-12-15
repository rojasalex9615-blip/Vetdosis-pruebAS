import 'package:vetdosis_pro/modules/ai/domain/ai_repository.dart';
import 'package:vetdosis_pro/modules/ai/presentation/starter_help_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/ai/presentation/patient_intake.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_draft.dart';
import 'package:vetdosis_pro/modules/patients/presentation/patient_form.dart';
import 'package:vetdosis_pro/modules/patients/presentation/patients_screen.dart';
import 'ai_plans_test.dart' show AiFake;
import 'patients_test.dart' show membership;
import 'patients_visual_test.dart' show CatalogPatients;
import 'support/fake_auth.dart';

const command = 'Registra un paciente: Luna, Canino, hembra, raza: Labrador';

class LocalHelpFake implements StarterAiRepository {
  int requests = 0;
  @override
  Future<Map<String, dynamic>> starterStatus(String clinic) async => {
    'enabled': true,
    'used': 0,
    'limit': 5,
  };
  @override
  Future<String> starterChat(
    String clinic,
    String? chat,
    String message,
    String op,
  ) async {
    requests++;
    return 'help';
  }

  @override
  Future<String> starterHelp(String clinic, String topic, String op) =>
      throw UnimplementedError();
}

void main() {
  test(
    'local intent requires an explicit command and never guesses owner fields',
    () {
      expect(PatientDraft.isCommand('¿Cómo registro un paciente?'), isFalse);
      expect(PatientDraft.isCommand(command), isTrue);
      final d = PatientDraft.parse(command);
      expect(
        [d.name, d.species, d.sex, d.breed],
        ['Luna', 'Canino', 'hembra', 'Labrador'],
      );
      expect(PatientDraft.parse('nuevo paciente').species, isEmpty);
      expect(PatientDraft.parse('nombre: Ñoño; especie: Conejo').name, 'Ñoño');
      for (final bad in [
        'Luna, tutor: Pedro',
        'Luna, Canino, 4 kg',
        'Luna, nombre: Sol',
        'Luna, perro, macho, hembra',
      ]) {
        expect(() => PatientDraft.parse(bad), throwsFormatException);
      }
    },
  );

  Future<({CatalogPatients patients, AuthViewModel auth, CoreViewModel core})>
  host(WidgetTester t, {ClinicRole role = ClinicRole.admin}) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    final fake = FakeAuth()..rows = [membership(role)];
    final auth = AuthViewModel(fake);
    await auth.start();
    final settings = SettingsRepository();
    final core = CoreViewModel(settings, await settings.load())
      ..navigate('Asistente IA');
    final patients = CatalogPatients();
    await t.pumpWidget(
      VetDosisApp(
        model: core,
        auth: auth,
        requireAuth: true,
        patients: patients,
        ai: AiFake(),
      ),
    );
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const SizedBox());
      t.view.resetPhysicalSize();
      t.view.resetDevicePixelRatio();
      auth.dispose();
      core.dispose();
      await fake.controller.close();
    });
    return (patients: patients, auth: auth, core: core);
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets(
    'Local shortcut, editable preview, explicit save and focus on record',
    (t) async {
      final app = await host(t);
      await tap(t, find.text('Registrar paciente'));
      await t.enterText(
        find.descendant(
          of: find.byType(PatientActions),
          matching: find.byType(TextField),
        ),
        command,
      );
      await tap(t, find.text('Revisar alta'));
      expect(app.patients.writes, 0);
      expect(find.text('Luna'), findsOneWidget);
      expect(find.text('Canino'), findsOneWidget);
      expect(find.text('Labrador'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, 'Lunita');
      await t.scrollUntilVisible(
        find.text('Confirmar y crear paciente'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(t, find.text('Confirmar y crear paciente'));
      expect(app.patients.writes, 1);
      expect(app.patients.roster.last.name, 'Lunita');
      expect(app.core.screen, 'Pacientes');
      expect(
        t.widget<PatientsScreen>(find.byType(PatientsScreen)).focusPatientId,
        'new',
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Private command without provider opens a draft and logout dismisses it',
    (t) async {
      final app = await host(t);
      await tap(t, find.widgetWithText(OutlinedButton, 'Historial'));
      await tap(t, find.text('Mi chat'));
      await t.enterText(find.byType(TextField).last, command);
      await t.pumpAndSettle();
      expect(find.textContaining('Alta local'), findsOneWidget);
      await tap(t, find.byTooltip('Revisar alta'));
      expect(find.byType(PatientForm), findsOneWidget);
      await app.auth.signOut();
      await t.pumpAndSettle();
      expect(find.byType(PatientForm), findsNothing);
      expect(app.patients.writes, 0);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Auxiliary cannot create patients from assistant', (t) async {
    final app = await host(t, role: ClinicRole.auxiliar);
    expect(find.text('Registrar paciente'), findsNothing);
    expect(app.patients.ownerReads, 0);
  });
  testWidgets('Open catalog without writing', (t) async {
    final app = await host(t);
    await tap(t, find.text('Abrir Pacientes'));
    expect(app.core.screen, 'Pacientes');
    expect(app.patients.writes, 0);
  });

  for (final revoke in [true, false]) {
    testWidgets(
      'Help command stays local, recheck module and retry safely (revoked=$revoke)',
      (t) async {
        final patients = CatalogPatients();
        final help = LocalHelpFake();
        final active = ValueNotifier(true);
        addTearDown(active.dispose);
        String? created;
        final intake = PatientIntake(
          repository: patients,
          member: membership(ClinicRole.recepcion),
          session: active,
          current: () => true,
          verifyModule: () async => active.value,
          navigate: (id) => created = id,
        );
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: StarterHelpPanel(
                  repository: help,
                  chats: AiFake(),
                  clinic: 'a',
                  patientIntake: intake,
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField), command);
        await t.pumpAndSettle();
        expect(find.text('Enviar'), findsNothing);
        await tap(t, find.text('Revisar alta'));
        expect(find.byType(PatientForm), findsOneWidget);
        expect(patients.writes, 0);
        if (revoke) {
          active.value = false;
        } else {
          patients.failWrite = true;
        }
        await t.scrollUntilVisible(
          find.text('Confirmar y crear paciente'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tap(t, find.text('Confirmar y crear paciente'));
        expect(created, isNull);
        expect(patients.writes, 0);
        if (revoke) {
          expect(patients.attempts, isEmpty);
          await t.pageBack();
          await t.pumpAndSettle();
          await tap(t, find.text('Salir sin guardar'));
          expect(find.byType(PatientForm), findsNothing);
        } else {
          await tap(t, find.text('Confirmar y crear paciente'));
          expect(patients.attempts.length, 2);
          expect(patients.attempts.toSet().length, 1);
          expect(patients.writes, 1);
          expect(created, 'new');
        }
        expect(help.requests, 0);
        expect(t.takeException(), isNull);
      },
    );
  }
}
