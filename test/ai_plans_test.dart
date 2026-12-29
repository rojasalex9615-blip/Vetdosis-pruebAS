import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/brand_gradient.dart';
import 'package:vetdosis_pro/core/widgets/contrast.dart';
import 'package:vetdosis_pro/modules/ai/domain/ai_repository.dart';
import 'package:vetdosis_pro/modules/ai/presentation/ai_view_model.dart';
import 'package:vetdosis_pro/modules/ai/presentation/ai_screen.dart';
import 'package:vetdosis_pro/modules/subscriptions/domain/subscription_repository.dart';
import 'package:vetdosis_pro/modules/subscriptions/presentation/subscription_screen.dart';
import 'package:vetdosis_pro/modules/auth/domain/auth_repository.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'support/fake_auth.dart';

const personal = ClinicMembership(
  clinicId: 'personal',
  clinicName: 'Mi espacio personal',
  userId: 'user-a',
  role: ClinicRole.admin,
  workspaceKind: 'personal',
);

class AiFake implements AiRepository {
  bool fail = false;
  Completer<Map<String, dynamic>>? delayed;
  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async {
    if (fail) throw StateError('denied');
    if (delayed != null) return delayed!.future;
    return {
      'chats': [
        {
          'id': 'chat',
          'owner_id': 'user-a',
          'title': 'Mi chat',
          'visibility': 'private',
          'context_mode': 'none',
          'version': 1,
          'audience': [],
        },
      ],
      'connections': [],
      'daily_used': 0,
      'daily_limit': 5,
    };
  }

  @override
  Future<List<Map<String, dynamic>>> messages(String chat) async => [
    {'role': 'user', 'body': 'Privado'},
  ];
  @override
  Future<String> create(
    String clinic,
    String title,
    String operation, {
    String kind = AiChatKind.assistant,
  }) async => 'chat';
  @override
  Future<void> policy(
    String chat,
    int version,
    String visibility,
    String context,
    List<String> audience,
  ) async {}
  @override
  Future<void> delete(String chat) async {}
  @override
  Future<void> abandon(String chat) async {}
  @override
  Future<void> saveKey(
    String provider,
    String scope,
    String clinic,
    String key,
  ) async {}
  @override
  Future<void> rotateKey(String connection, String key) async {}
  @override
  Future<void> disableKey(String connection) async {}
  @override
  Future<List<Map<String, dynamic>>> models(String connection) async => [];
  @override
  Future<void> send(
    String chat,
    String connection,
    String model,
    String message,
    String operation,
    bool personal,
    bool team,
  ) async {}
}

/// Two chats so the lateral history rail has something to switch between.
class TwoChatFake extends AiFake {
  String? opened;
  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async {
    final d = await super.dashboard(clinic);
    d['chats'] = [
      {
        'id': 'chat-private',
        'owner_id': 'user-a',
        'title': 'Chat privado',
        'visibility': 'private',
        'context_mode': 'none',
        'version': 1,
        'audience': [],
      },
      {
        'id': 'chat-shared',
        'owner_id': 'user-b',
        'title': 'Chat compartido',
        'visibility': 'clinic',
        'context_mode': 'none',
        'version': 1,
        'audience': [],
      },
    ];
    return d;
  }

  @override
  Future<List<Map<String, dynamic>>> messages(String chat) async {
    opened = chat;
    return [
      {
        'role': 'assistant',
        'body': chat == 'chat-shared'
            ? 'Mensaje del chat compartido'
            : 'Mensaje del chat privado',
      },
    ];
  }
}

/// Records the kind used when the screen creates a chat.
class RecordingCreateFake extends AiFake {
  String? lastKind;
  @override
  Future<String> create(
    String clinic,
    String title,
    String operation, {
    String kind = AiChatKind.assistant,
  }) async {
    lastKind = kind;
    return 'created';
  }
}

/// Every chat arrives in `chats` with its kind, as `ai_dashboard` returns it
/// after the split: one assistant chat, plus an included-help chat and a
/// support draft that must stay out of the assistant history.
class MixedChatsFake extends AiFake {
  String? opened;
  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async {
    final d = await super.dashboard(clinic);
    d['chats'] = [
      {
        'id': 'chat-real',
        'owner_id': 'user-a',
        'title': 'Chat del asistente',
        'visibility': 'private',
        'context_mode': 'none',
        'version': 1,
        'audience': [],
        'kind': 'assistant',
      },
      {
        'id': 'chat-help',
        'owner_id': 'user-a',
        'title': 'Ayuda incluida · Primeros pasos',
        'visibility': 'private',
        'context_mode': 'none',
        'version': 1,
        'audience': [],
        'kind': 'help',
      },
      {
        'id': 'chat-support',
        'owner_id': 'user-a',
        'title': 'Ayuda de soporte',
        'visibility': 'private',
        'context_mode': 'none',
        'version': 1,
        'audience': [],
        'kind': 'support',
      },
    ];
    return d;
  }

  @override
  Future<List<Map<String, dynamic>>> messages(String chat) async {
    opened = chat;
    return [
      {'role': 'user', 'body': 'Mensaje de $chat'},
    ];
  }
}

class PlanFake implements SubscriptionRepository {
  int requests = 0;
  int checkoutAttempts = 0;
  bool canManage = true;
  bool dashboardFails = false;
  bool requestFails = false;
  bool includeComplete = false;
  String? requestedCode;
  String? requestedPeriod;
  final savedRequests = <Map<String, dynamic>>[];
  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async {
    if (dashboardFails) throw StateError('denied');
    return {
      'can_manage': canManage,
      'workspace': {'kind': 'personal'},
      'effective': {
        'name': 'Gratis',
        'code': 'free',
        'patient_limit': 50,
        'storage_bytes': 262144000,
        'ai_daily': 5,
      },
      'patients': 0,
      'usage_bytes': '0',
      'reward_points': '0',
      'billing_enabled': false,
      'reward_enabled': false,
      'grants': [],
      'requests': List.of(savedRequests),
      'plans': [
        if (includeComplete)
          {
            'code': 'individual_complete',
            'name': 'Individual Completo',
            'monthly_cents': 19900,
            'annual_cents': 199000,
            'patient_limit': 5000,
            'storage_bytes': 2147483648,
            'ai_daily': 200,
            'team': false,
          },
        {
          'code': 'individual',
          'name': 'Individual',
          'monthly_cents': 19900,
          'annual_cents': 199000,
          'patient_limit': 5000,
          'storage_bytes': 2147483648,
          'ai_daily': 200,
          'team': false,
        },
      ],
    };
  }
  @override
  Future<void> request(
    String clinic,
    String plan,
    String period,
    String operation,
  ) async {
    requests++;
    if (requestFails) throw StateError('denied');
    requestedCode = plan;
    requestedPeriod = period;
    savedRequests.add({
      'id': 'request-$requests',
      'plan_code': plan,
      'period': period,
      'requested_by': 'user-a',
    });
  }

  @override
  Future<String> checkout(String request) async {
    checkoutAttempts++;
    throw StateError('disabled');
  }
  @override
  Future<void> redeem(String clinic, String operation) async {}
}

class TrialPlanFake extends PlanFake implements LaunchTrialRepository {
  bool trialEligible = true;
  int activations = 0;
  String? chosenPlan;
  Map<String, dynamic>? claim;

  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async {
    final data = await super.dashboard(clinic);
    data['launch_trial'] = {
      'eligible': trialEligible && canManage && claim == null,
      'plan_code': 'individual_complete',
      'claim': claim,
    };
    if (claim?['active'] == true) {
      data['effective'] = {
        'name': 'Individual Completo',
        'code': 'individual_complete',
        'patient_limit': 5000,
        'storage_bytes': 2147483648,
        'ai_daily': 200,
      };
    }
    return data;
  }

  @override
  Future<Map<String, dynamic>> startTrial(String clinic, String plan) async {
    activations++;
    chosenPlan = plan;
    claim = {
      'days': 30,
      'plan_code': plan,
      'ends_at': '2027-01-28T12:00:00Z',
      'active': true,
    };
    return claim!;
  }
}

class SubscriptionLifecycleFake extends TrialPlanFake
    implements PaidCheckoutRepository {
  bool billing = false;
  bool rejectTrial = false;
  bool rejectCheckout = false;
  int confirmedCheckoutAttempts = 0;
  Map<String, dynamic>? acceptedQuote;

  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async {
    final data = await super.dashboard(clinic);
    data['billing_enabled'] = billing;
    data['launch_checkout'] = {
      'eligible': billing,
      'offer_type': 'launch',
      'status': claim?['active'] == true ? 'trial_active' : 'eligible',
    };
    data['launch_offers'] = [
      {'plan_code': 'individual', 'launch_monthly_cents': 5000,
       'launch_annual_cents': 50000},
    ];
    // Prices used by this fixture match the published launch matrix.
    for (final plan in data['plans'] as List) {
      if (plan['code'] == 'individual') {
        plan['monthly_cents'] = 9900;
        plan['annual_cents'] = 99000;
      }
    }
    return data;
  }

  @override
  Future<Map<String, dynamic>> startTrial(String clinic, String plan) async {
    if (rejectTrial) {
      activations++;
      throw StateError('not eligible');
    }
    return super.startTrial(clinic, plan);
  }

  @override
  Future<String> checkoutConfirmed({
    required String request, required String plan, required String period,
    required int amountCents, required String offerType,
  }) async {
    confirmedCheckoutAttempts++;
    acceptedQuote = {'request': request, 'plan': plan, 'period': period,
      'amount': amountCents, 'offer': offerType};
    if (rejectCheckout) throw StateError('payment unavailable');
    // No test ever opens an external checkout or submits a payment.
    return 'https://invalid.example/checkout';
  }
}

class PersonalAuthFake extends FakeAuth implements PersonalWorkspaceRepository {
  bool created = false;
  @override
  Future<void> createPersonalWorkspace() async {
    created = true;
  }

  @override
  Future<List<ClinicMembership>> memberships() async => [
    member,
    if (created) personal,
  ];
}

void main() {
  test(
    'Entering personal workspace selects it without a clinic invitation',
    () async {
      final repo = PersonalAuthFake();
      final vm = AuthViewModel(repo);
      await vm.start();
      expect(vm.active, member);
      await vm.createPersonalWorkspace();
      expect(vm.active?.isPersonal, true);
      expect(vm.active?.clinicId, 'personal');
      vm.dispose();
      await repo.controller.close();
    },
  );
  test('AI clears previous messages when access is revoked', () async {
    final repo = AiFake();
    final vm = AiViewModel(repo, 'personal');
    await vm.load(chat: 'chat');
    expect(vm.messages, hasLength(1));
    repo.fail = true;
    await vm.load();
    expect(vm.messages, isEmpty);
    expect(vm.selected, isNull);
    vm.dispose();
  });
  test(
    'A stale AI response cannot overwrite a new selection or disposed model',
    () async {
      final repo = AiFake();
      final vm = AiViewModel(repo, 'personal');
      final stale = Completer<Map<String, dynamic>>();
      repo.delayed = stale;
      final a = vm.load(chat: 'chat');
      repo.delayed = null;
      await vm.load();
      stale.complete({'chats': [], 'connections': []});
      await a;
      expect(vm.rows('chats'), hasLength(1));
      vm.dispose();
    },
  );
  testWidgets(
    'Launch offers match public prices and offer interest without checkout',
    (tester) async {
      final repo = PlanFake();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SubscriptionScreen(repository: repo, member: personal),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('\$50 MXN/mes'), findsOneWidget);
      expect(find.text('\$100 MXN/mes'), findsOneWidget);
      expect(find.text('\$300 MXN/mes'), findsOneWidget);
      expect(find.text('Anual'), findsOneWidget);
      expect(find.textContaining('Abrir pago seguro'), findsNothing);
      expect(find.text('Registrar interés (sin cobro)'), findsOneWidget);
      // RPBI ya no aparece como futuro; conserva la hoja de ruta vigente.
      expect(find.text('Control de RPBI'), findsNothing);
      expect(find.text('Automatizaciones del asistente IA'), findsOneWidget);
      expect(find.text('Pasarela de pagos'), findsOneWidget);
      expect(repo.requests, 0);
      expect(repo.checkoutAttempts, 0);
    },
  );
  testWidgets('Authenticated trial activation uses no checkout and shows the returned term', (
    tester,
  ) async {
    final repo = TrialPlanFake()..includeComplete = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SubscriptionScreen(repository: repo, member: personal),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.text('Activar prueba gratis');
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(repo.activations, 1);
    expect(repo.chosenPlan, 'individual_complete');
    expect(repo.checkoutAttempts, 0);
    expect(repo.requests, 0);
    expect(button, findsNothing);
    expect(find.textContaining('Tu prueba termina el'), findsOneWidget);
    expect(find.text('Acceso vigente: Individual Completo'), findsOneWidget);
  });

  testWidgets('Free access, trial, and expiration preserve existing usage and never call checkout', (tester) async {
    final repo = SubscriptionLifecycleFake()..includeComplete = true;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: SubscriptionScreen(repository: repo, member: personal),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Acceso vigente: Gratis'), findsOneWidget);
    expect(find.text('0 de 50'), findsOneWidget);
    final button = find.text('Activar prueba gratis');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(repo.activations, 1);
    expect(find.text('Acceso vigente: Individual Completo'), findsOneWidget);
    expect(find.textContaining('No hay renovación automática'), findsOneWidget);
    repo.claim = {...repo.claim!, 'active': false};
    final refresh = find.byTooltip('Actualizar planes y estado');
    await tester.ensureVisible(refresh);
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(find.text('Acceso vigente: Gratis'), findsOneWidget);
    expect(find.text('0 de 50'), findsOneWidget);
    expect(find.textContaining('Tu prueba terminó'), findsOneWidget);
    expect(button, findsNothing);
    expect(repo.checkoutAttempts, 0);
    expect(repo.confirmedCheckoutAttempts, 0);
    expect(repo.requests, 0);
  });

  testWidgets('A rejected trial remains free without a false success or checkout', (tester) async {
    final repo = SubscriptionLifecycleFake()..rejectTrial = true;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: SubscriptionScreen(repository: repo, member: personal),
    ))));
    await tester.pumpAndSettle();
    final button = find.text('Activar prueba gratis');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(repo.activations, 1);
    expect(repo.claim, isNull);
    expect(find.text('Acceso vigente: Gratis'), findsOneWidget);
    expect(find.textContaining('No se pudo activar la prueba'), findsOneWidget);
    expect(find.textContaining('días activada'), findsNothing);
    expect(repo.confirmedCheckoutAttempts, 0);
  });

  testWidgets('An active trial blocks a paid request even if eligibility is stale', (tester) async {
    final repo = SubscriptionLifecycleFake()
      ..billing = true
      ..claim = {'days': 30, 'active': true, 'ends_at': '2027-01-28T12:00:00Z'};
    repo.savedRequests.add({'id':'fixture-request', 'plan_code':'individual',
      'period':'monthly', 'requested_by':'user-a'});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: SubscriptionScreen(repository: repo, member: personal),
    ))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Tu prueba gratis está activa'), findsOneWidget);
    expect(find.textContaining('Abrir pago seguro'), findsNothing);
    expect(repo.confirmedCheckoutAttempts, 0);
  });

  testWidgets('Paid checkout requires explicit quoted price confirmation and rejects failed checkout', (tester) async {
    final repo = SubscriptionLifecycleFake()
      ..billing = true
      ..trialEligible = false
      ..rejectCheckout = true;
    repo.savedRequests.add({'id':'fixture-request', 'plan_code':'individual',
      'period':'monthly', 'requested_by':'user-a'});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: SubscriptionScreen(repository: repo, member: personal),
    ))));
    await tester.pumpAndSettle();
    final open = find.text('Abrir pago seguro · individual monthly');
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.text('Confirma el precio recurrente'), findsOneWidget);
    expect(find.textContaining('IVA incluido, cada mes'), findsOneWidget);
    expect(find.textContaining('MXN MXN'), findsNothing);
    expect(repo.confirmedCheckoutAttempts, 0);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(repo.confirmedCheckoutAttempts, 0);
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar a Stripe'));
    await tester.pumpAndSettle();
    expect(repo.confirmedCheckoutAttempts, 1);
    expect(repo.acceptedQuote, {'request':'fixture-request', 'plan':'individual',
      'period':'monthly', 'amount':5000, 'offer':'launch'});
    expect(find.text('Acceso vigente: Gratis'), findsOneWidget);
    expect(find.textContaining('No se pudo abrir el pago seguro'), findsOneWidget);
  });

  testWidgets('Trial CTA remains hidden when server says ineligible', (
    tester,
  ) async {
    final repo = TrialPlanFake()..trialEligible = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SubscriptionScreen(repository: repo, member: personal),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Activar prueba gratis'), findsNothing);
    expect(repo.activations, 0);
    expect(repo.checkoutAttempts, 0);
  });

  testWidgets('Interest persists without checkout when billing is disabled', (
    tester,
  ) async {
    final repo = PlanFake();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SubscriptionScreen(repository: repo, member: personal),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final annual = find.text('Anual');
    await tester.ensureVisible(annual);
    await tester.tap(annual);
    await tester.pumpAndSettle();
    final button = find.text('Registrar interés (sin cobro)');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(repo.requests, 1);
    expect(repo.requestedCode, 'individual');
    expect(repo.requestedPeriod, 'annual');
    expect(repo.checkoutAttempts, 0);
    expect(find.text('Solicitudes registradas'), findsOneWidget);
    expect(find.textContaining('Abrir pago seguro'), findsNothing);
  });

  testWidgets('Personal workspace can select the separate Complete plan without charging', (
    tester,
  ) async {
    final repo = PlanFake()..includeComplete = true;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: SubscriptionScreen(repository: repo, member: personal),
    ))));
    await tester.pumpAndSettle();
    final complete = find.widgetWithText(ChoiceChip, 'Individual Completo');
    expect(complete, findsOneWidget);
    await tester.ensureVisible(complete);
    await tester.tap(complete);
    await tester.pumpAndSettle();
    final button = find.text('Registrar interés (sin cobro)');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(repo.requestedCode, 'individual_complete');
    expect(repo.checkoutAttempts, 0);
  });

  testWidgets('Interest is hidden without management access or a fresh plan', (
    tester,
  ) async {
    final repo = PlanFake()..canManage = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SubscriptionScreen(repository: repo, member: personal),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Registrar interés (sin cobro)'), findsNothing);
    repo.canManage = true;
    await tester.tap(find.byTooltip('Actualizar planes y estado'));
    await tester.pumpAndSettle();
    expect(find.text('Registrar interés (sin cobro)'), findsOneWidget);
    repo.dashboardFails = true;
    await tester.tap(find.byTooltip('Actualizar planes y estado'));
    await tester.pumpAndSettle();
    expect(find.text('Registrar interés (sin cobro)'), findsNothing);
    expect(repo.requests, 0);
    expect(repo.checkoutAttempts, 0);
  });

  testWidgets('Rejected interest never claims a saved request or opens checkout', (
    tester,
  ) async {
    final repo = PlanFake()..requestFails = true;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SubscriptionScreen(repository: repo, member: personal),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.text('Registrar interés (sin cobro)');
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(repo.requests, 1);
    expect(repo.checkoutAttempts, 0);
    expect(find.text('No se pudo registrar la solicitud.'), findsOneWidget);
    expect(find.text('Solicitudes registradas'), findsNothing);
  });

  testWidgets(
    'Personal AI shows privacy controls but does not offer shared context',
    (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AiScreen(repository: AiFake(), member: personal),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // El historial vive en el panel lateral deslizante en pantalla angosta.
      await tester.tap(find.widgetWithText(OutlinedButton, 'Historial'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mi chat'));
      await tester.pumpAndSettle();
      expect(find.text('Privado'), findsOneWidget);
      expect(
        find.text('Usar chats compartidos autorizados para mi rol'),
        findsNothing,
      );
      // El envío es el botón circular del composer; sin autorización,
      // proveedor y modelo no tiene acción.
      final send = tester.widget<InkWell>(
        find.byKey(const ValueKey('ai-send')),
      );
      expect(send.onTap, isNull);
    },
  );

  testWidgets(
    'La burbuja propia y el envío se leen sobre el degradado de marca',
    (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AiScreen(repository: AiFake(), member: personal),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(OutlinedButton, 'Historial'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mi chat'));
      await tester.pumpAndSettle();

      // Los tramos de marca son claros: el blanco fijo que llevaba la burbuja
      // daba 1.8:1 sobre el aqua. Se mide contra cada tramo, no el promedio.
      final burbuja = tester
          .widgetList<SelectableText>(find.byType(SelectableText))
          .firstWhere((w) => w.data == 'Privado');
      final tinta = burbuja.style!.color!;
      for (final tramo in brandGradientColors) {
        expect(
          contrastRatio(tinta, tramo),
          greaterThanOrEqualTo(3),
          reason: 'el texto de la burbuja se pierde sobre un tramo',
        );
      }

      final envio = tester.widget<Icon>(
        find.descendant(
          of: find.byKey(const ValueKey('ai-send')),
          matching: find.byType(Icon),
        ),
      );
      expect(
        envio.color,
        tinta,
        reason: 'el envío no comparte la tinta medida para el degradado',
      );
    },
  );

  testWidgets(
    'Wide layout shows the history as a lateral rail and switching chats loads its messages',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = TwoChatFake();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AiScreen(repository: repository, member: personal),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Historial'), findsOneWidget);
      expect(find.text('Chat privado'), findsOneWidget);
      expect(find.text('Chat compartido'), findsOneWidget);
      // The narrow-mode chip row is not used when the rail is visible.
      expect(find.byType(ChoiceChip), findsNothing);
      await tester.tap(find.text('Chat compartido'));
      await tester.pumpAndSettle();
      expect(repository.opened, 'chat-shared');
      expect(find.text('Mensaje del chat compartido'), findsOneWidget);
    },
  );

  testWidgets('A support/draft query does not share the app chat history', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AiScreen(
              repository: TwoChatFake(),
              member: personal,
              initialDraft: 'Ayúdame con un problema de uso de VetDosis Pro.',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Historial'), findsNothing);
    expect(find.text('Nuevo chat'), findsNothing);
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.text('Chat privado'), findsNothing);
    expect(find.text('Chat compartido'), findsNothing);
  });

  testWidgets(
    'Assistant history leaves out the included help and support drafts',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MixedChatsFake();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AiScreen(repository: repository, member: personal),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Chat del asistente'), findsOneWidget);
      expect(find.text('Ayuda incluida · Primeros pasos'), findsNothing);
      expect(find.text('Ayuda de soporte'), findsNothing);
      // The rail lists assistant chats only.
      expect(find.byType(ListTile), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'A support draft is created with its own kind and stays out of the history',
    (tester) async {
      final repository = RecordingCreateFake();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AiScreen(
                repository: repository,
                member: personal,
                initialDraft: 'Ayúdame con un problema de uso de VetDosis Pro.',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(repository.lastKind, AiChatKind.support);
      expect(find.text('Historial'), findsNothing);
    },
  );

  testWidgets(
    'Without an open chat the screen invites to start a conversation',
    (tester) async {
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: AiScreen(repository: AiFake(), member: personal),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Inicia una conversación'), findsOneWidget);
      expect(find.text('Nueva Conversación'), findsOneWidget);
      final button = find.widgetWithText(FilledButton, 'Nueva Conversación');
      expect(tester.getSize(button).height, lessThanOrEqualTo(48));
      expect(tester.getSize(button).height, greaterThanOrEqualTo(40));
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .ancestor(
                          of: button,
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      final ink = tester
          .widget<Text>(find.text('Nueva Conversación'))
          .style!
          .color!;
      for (final color in (decoration.gradient! as LinearGradient).colors) {
        expect(contrastRatio(ink, color), greaterThanOrEqualTo(4.5));
      }

      expect(find.byKey(const ValueKey('ai-send')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('On a phone the history opens as a sliding side panel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = TwoChatFake();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AiScreen(repository: repository, member: personal),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Narrow mode does not show the rail inline; the chips are gone too.
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byType(ListTile), findsNothing);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Historial'));
    await tester.pumpAndSettle();
    // The panel lists the assistant history.
    expect(find.byType(ListTile), findsNWidgets(2));
    await tester.tap(find.text('Chat compartido'));
    await tester.pumpAndSettle();
    expect(repository.opened, 'chat-shared');
    expect(find.text('Mensaje del chat compartido'), findsOneWidget);
  });

  test(
    'Opening a direct chat resolves it without adding it to the history',
    () async {
      final vm = AiViewModel(MixedChatsFake(), 'personal');
      await vm.load(chat: 'chat-support');
      expect(vm.selected, 'chat-support');
      expect(vm.chatById('chat-support')?['title'], 'Ayuda de soporte');
      expect(vm.history.map((c) => c['id']), isNot(contains('chat-support')));
      expect(vm.history.map((c) => c['id']), isNot(contains('chat-help')));
      expect(vm.history.map((c) => c['id']), contains('chat-real'));
      vm.dispose();
    },
  );
}

