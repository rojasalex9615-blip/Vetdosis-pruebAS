import 'package:vetdosis_pro/modules/ai/domain/local_action.dart';
import 'package:vetdosis_pro/modules/ai/presentation/local_tools.dart';
import 'package:vetdosis_pro/modules/doses/presentation/vademecum_screen.dart';
import 'package:vetdosis_pro/modules/operations/presentation/operations_screen.dart';
import 'agenda_capture_test.dart' show AgendaFake;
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
import 'product_usage_service_test.dart' show Fixture;
import 'patients_test.dart' show membership;
import 'patients_visual_test.dart' show CatalogPatients;
import 'support/fake_auth.dart';

const naturalCommand = 'Abre el formulario de registro de un paciente nuevo llamado Toby, canino, macho, Labrador';
class ProposalFake extends AiFake implements AiActionRepository {
  int proposals = 0;
  String? reply = 'patient_intake';
  @override
  Future<Map<String,dynamic>> dashboard(String clinic) async {
    final data = await super.dashboard(clinic);
    data['connections'] = [{'id':'fixture','provider':'google','scope':'personal'}];
    (data['chats'] as List).first['kind'] = AiChatKind.assistant;
    return data;
  }
  @override
  Future<List<Map<String,dynamic>>> models(String connection) async =>
    [{'id':'fixture-model','name':'Modelo ficticio'}];
  @override
  Future<String?> proposeAction(String chat, String connection, String model,
      String message, String operation, bool personal, bool team, String actionKind) async {
    proposals++;
    expect(message, naturalCommand);
    expect(actionKind, 'patient_intake');
    expect(personal, isFalse);
    expect(team, isFalse);
    return reply;
  }
}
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
  host(
    WidgetTester t, {
    ClinicRole role = ClinicRole.admin,
    bool integrated = false,
    Fixture? usage,
    AiRepository? ai,
  }) async {
    SharedPreferences.setMockInitialValues({
      if (integrated) 'assistant.ui.v1.user-a:a': '{"integrated":true,"y":1}',
    });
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
        operations: AgendaFake(),
        ai: ai ?? AiFake(),
        usageFactory: usage?.service,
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
      final usage = Fixture()..noticeVersion = 'qa-telemetry-synthetic'..granted = true;
      final app = await host(t, usage: usage);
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
      expect(usage.featureEvents, isEmpty);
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
      expect(usage.featureEvents.map((e) => e.$2).toList(), [
        {'p_feature': 'feature_local_record_saved', 'p_platform': 'web'},
      ]);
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
  testWidgets('Natural command opens real local form without provider or write', (t) async {
    final app = await host(t);
    await tap(t, find.widgetWithText(OutlinedButton, 'Historial'));
    await tap(t, find.text('Mi chat'));
    await t.enterText(find.byType(TextField).last, naturalCommand);
    await t.pumpAndSettle();
    await tap(t, find.byTooltip('Revisar alta'));
    expect(find.byType(PatientForm), findsOneWidget);
    expect(find.text('Toby'), findsOneWidget);
    expect(find.text('Labrador'), findsOneWidget);
    expect(app.patients.writes, 0);
  });
  testWidgets('Mock model proposal requires consent and explicit opening, never writes', (t) async {
    final provider = ProposalFake();
    final usage = Fixture()..noticeVersion = 'qa-telemetry-synthetic'..granted = true;
    final app = await host(t, ai: provider, usage: usage);
    await tap(t, find.widgetWithText(OutlinedButton, 'Historial'));
    await tap(t, find.text('Mi chat'));
    await tap(t, find.byTooltip('Opciones del chat'));
    await tap(t, find.byType(DropdownButtonFormField<String>).first);
    await tap(t, find.text('Gemini (Google) · Solo mi cuenta').last);
    await tap(t, find.byType(DropdownButtonFormField<String>).last);
    await tap(t, find.text('Modelo ficticio').last);
    Navigator.of(t.element(find.text('Opciones del chat').last)).pop();
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, naturalCommand);
    await t.pumpAndSettle();
    if (!modelActionBridgeQaEnabled) {
      expect(find.text('Solicitar propuesta al modelo'), findsNothing);
      expect(provider.proposals, 0);
      await tap(t, find.byTooltip('Revisar alta'));
      expect(find.byType(PatientForm), findsOneWidget);
      expect(find.text('Toby'), findsOneWidget);
      expect(app.patients.writes, 0);
      expect(provider.proposals, 0);
      expect(usage.featureEvents.where((e) => e.$2['p_feature'] == 'feature_ai_send_done'), isEmpty);
      return;
    }
    await tap(t, find.text('Solicitar propuesta al modelo'));
    expect(t.widget<InkWell>(find.byKey(const ValueKey('ai-send'))).onTap, isNull);
    expect(provider.proposals, 0);
    await tap(t, find.textContaining('Autorizo enviar solamente'));
    await t.ensureVisible(find.byKey(const ValueKey('ai-send')));
    await t.tap(find.byKey(const ValueKey('ai-send')));
    // The busy spinner remains animated behind the confirmation modal.
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(provider.proposals, 1);
    expect(usage.featureEvents, isEmpty);
    expect(find.byType(PatientForm), findsNothing);
    expect(app.patients.writes, 0);
    await t.tap(find.text('Abrir').last);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(PatientForm), findsOneWidget);
    expect(find.text('Toby'), findsOneWidget);
    expect(app.patients.writes, 0);
    expect(usage.featureEvents.where((e) => e.$2['p_feature'] == 'feature_ai_send_done'), isEmpty);
  });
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

  test(
    'Local commands preserve names, reject general questions and roll the date forward',
    () {
      expect(LocalAction.parse('¿Cómo busco un paciente?'), isNull);
      expect(LocalAction.parse('Registra un paciente: Luna'), isNull);
      expect(
        LocalAction.parse('Busca al paciente Lúna Pérez')!.query,
        'Lúna Pérez',
      );
      expect(LocalAction.parse('Citas de Luna')!.query, 'Luna');
      expect(
        LocalAction.parse(
          'Mi agenda de mañana',
          now: DateTime(2026, 12, 31, 23),
        )!.day,
        DateTime(2027),
      );
      expect(
        LocalAction.parse('Busca Meloxicam en el vademécum')!.query,
        'Meloxicam',
      );
      expect(
        LocalAction.parse('Busca marca: Ejemplo')!.target,
        LocalTarget.brand,
      );
      expect(
        LocalAction.parse('Abre las calculadoras')!.target,
        LocalTarget.calculations,
      );
    },
  );

  Future<void> chatCommand(WidgetTester t, String text, String label) async {
    await tap(t, find.widgetWithText(OutlinedButton, 'Historial'));
    await tap(t, find.text('Mi chat'));
    await t.enterText(find.byType(TextField).last, text);
    await t.pumpAndSettle();
    final button = find.byTooltip(label);
    await t.ensureVisible(button);
    await t.pumpAndSettle();
    await t.tap(button);
    // The picker stays open until a choice, and the catalog loads assets.
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
  }

  testWidgets('Chat opens an appointment draft without selecting a patient', (
    t,
  ) async {
    await host(t);
    await chatCommand(
      t,
      'Agenda una revisión para Luna mañana a las 10 y prepara un recordatorio',
      'Preparar cita',
    );
    await t.pumpAndSettle();
    expect(find.text('Borrador de cita'), findsOneWidget);
    await tap(t, find.text('Descartar'));
    expect(find.text('Borrador de cita'), findsNothing);
    expect(find.text('Agendar cita'), findsOneWidget);
  });

  testWidgets(
    'Assistant leaves the calculation shortcut accessible and hides it during chat',
    (t) async {
      final app = await host(t, integrated: true);
      app.core.navigate('Agenda');
      await t.pumpAndSettle();
      final bubble = find.byKey(const ValueKey('assistant-bubble'));
      final shortcut = find.byType(FloatingActionButton);
      expect(t.getBottomRight(bubble).dy, lessThan(t.getTopLeft(shortcut).dy));
      await tap(t, bubble);
      expect(shortcut, findsNothing);
      await tap(t, find.byTooltip('Minimizar chat'));
      expect(shortcut, findsOneWidget);
    },
  );

  testWidgets('Patient query is editable and never selects the first patient', (
    t,
  ) async {
    final app = await host(t);
    await chatCommand(t, 'Busca paciente Luna', 'Buscar paciente');
    expect(app.core.screen, 'Pacientes');
    expect(find.text('Luna'), findsOneWidget);
    expect(find.textContaining('Lúna DEMO'), findsWidgets);
    expect(find.textContaining('Michi DEMO'), findsNothing);
    expect(
      t.widget<PatientsScreen>(find.byType(PatientsScreen)).focusPatientId,
      isNull,
    );
    expect(app.core.launchFor(membership(ClinicRole.admin)), isNull);
    app.core.navigate('Inicio');
    expect(app.core.launchFor(app.auth.active), isNull);
    expect(app.patients.writes, 0);
  });

  testWidgets(
    'Menu opens filtered agenda with no conversation and clears the filter',
    (t) async {
      final app = await host(t);
      await tap(t, find.text('Acciones locales'));
      await t.enterText(
        find.descendant(
          of: find.byType(LocalToolMenu),
          matching: find.byType(TextField),
        ),
        'Luna',
      );
      await tap(t, find.text('Consultar agenda'));
      expect(app.core.screen, 'Agenda');
      expect(
        t.widget<OperationsScreen>(find.byType(OperationsScreen)).initialSearch,
        'Luna',
      );
      expect(
        find.text('No hay citas que coincidan con el filtro.'),
        findsOneWidget,
      );
      t
          .widget<InputChip>(find.widgetWithText(InputChip, 'Citas de Luna'))
          .onDeleted!();
      await t.pumpAndSettle();
      expect(
        find.text('No hay citas que coincidan con el filtro.'),
        findsNothing,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Catalog command opens the commercial tab with the requested filter',
    (t) async {
      final usage = Fixture()..noticeVersion = 'qa-telemetry-synthetic'..granted = true;
      final app = await host(t, usage: usage);
      expect(usage.featureEvents, isEmpty);
      await chatCommand(t, 'Busca marca: Ejemplo', 'Buscar marca');
      expect(usage.featureEvents.map((e) => e.$2).toList(), [
        {'p_feature': 'feature_local_tool_open', 'p_platform': 'web'},
      ]);
      expect(app.core.screen, 'Vademécum');
      final screen = t.widget<VademecumScreen>(find.byType(VademecumScreen));
      expect(screen.commercial, isTrue);
      expect(screen.initialQuery, 'Ejemplo');
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('Calculators use the existing sheet without choosing a tool', (
    t,
  ) async {
    final usage = Fixture()..noticeVersion = 'qa-telemetry-synthetic'..granted = true;
    final app = await host(t, usage: usage);
    await chatCommand(t, 'Abre las calculadoras', 'Elegir calculadora');
    expect(usage.featureEvents, isEmpty);
    expect(find.text('Accesos de cálculo'), findsOneWidget);
    expect(find.text('Dosis rápida'), findsOneWidget);
    expect(app.patients.writes, 0);
  });
  testWidgets(
    'Help query bypasses the provider even when an action is unavailable',
    (t) async {
      final help = LocalHelpFake();
      LocalAction? result;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StarterHelpPanel(
                repository: help,
                chats: AiFake(),
                clinic: 'a',
                localTools: LocalTools({LocalTarget.agenda}, (c, a) async {
                  result = a;
                }),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'Busca paciente Luna');
      await t.pumpAndSettle();
      expect(find.text('Enviar'), findsNothing);
      expect(find.textContaining('Acción no disponible'), findsOneWidget);
      await t.enterText(find.byType(TextField), 'Agenda de hoy');
      await t.pumpAndSettle();
      await tap(t, find.text('Consultar agenda'));
      expect(result!.day, isNotNull);
      expect(help.requests, 0);
    },
  );
}
