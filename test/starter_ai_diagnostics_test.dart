import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vetdosis_pro/modules/ai/data/supabase_ai_repository.dart';
import 'package:vetdosis_pro/modules/ai/domain/ai_repository.dart';
import 'package:vetdosis_pro/modules/ai/presentation/starter_help_panel.dart';

import 'ai_plans_test.dart' show AiFake;

const _ready = <String, dynamic>{
  'enabled': true,
  'provider': 'zai',
  'model': 'glm-4.7-flash',
  'limit': 5,
  'used': 0,
};

class _PanelRepository implements StarterAiRepository {
  _PanelRepository({this.statusFailure, this.sendFailure});

  final StarterAiFailure? statusFailure;
  final StarterAiFailure? sendFailure;
  final operations = <String>[];

  @override
  Future<Map<String, dynamic>> starterStatus(String clinic) async {
    final failure = statusFailure;
    if (failure != null) throw failure;
    return _ready;
  }

  @override
  Future<String> starterHelp(String clinic, String topic, String operation) =>
      throw UnimplementedError();

  @override
  Future<String> starterChat(
    String clinic,
    String? chat,
    String message,
    String operation,
  ) async {
    operations.add(operation);
    final failure = sendFailure;
    if (failure != null) throw failure;
    return 'synthetic-chat';
  }
}

Future<void> _pump(WidgetTester tester, StarterAiRepository repository) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: StarterHelpPanel(
            repository: repository,
            chats: AiFake(),
            clinic: 'clinic-1',
            onHumanSupport: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _compose(WidgetTester tester) async {
  await _tap(tester, find.byType(CheckboxListTile));
  final field = find.byType(TextField);
  await tester.ensureVisible(field);
  await tester.enterText(field, '¿Cómo registro una consulta?');
  await tester.pumpAndSettle();
}

void main() {
  const cases = [
    (
      403,
      'starter_ai_daily_limit',
      'Se agotó tu cuota diaria de ayuda incluida. Puedes continuar con soporte humano.',
    ),
    (
      403,
      'beta_write_denied',
      'No tienes permiso o sesión vigente para usar la ayuda incluida en esta clínica.',
    ),
    (
      503,
      'starter_ai_not_configured',
      'La ayuda incluida aún no está configurada en el servidor. Puedes continuar con la guía o abrir soporte humano.',
    ),
    (
      503,
      'starter_ai_unavailable',
      'El servicio de ayuda incluida no responde en este momento. Intenta de nuevo más tarde o abre soporte humano.',
    ),
  ];
  for (final (status, code, message) in cases) {
    for (final confirmed in code == 'starter_ai_unavailable'
        ? [false, true]
        : [false]) {
      test('HTTP $status $code se traduce; confirmado=$confirmed', () async {
        final client = SupabaseClient(
          'https://synthetic.invalid',
          'synthetic',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
          httpClient: MockClient((request) async {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            expect(body['action'], 'send');
            return http.Response(
              jsonEncode({
                'error': code,
                if (confirmed) 'request_failed': true,
              }),
              status,
              headers: const {'content-type': 'application/json'},
            );
          }),
        );
        addTearDown(client.dispose);
        final repository = SupabaseAiRepository(client);
        await expectLater(
          repository.starterChat('clinic-1', null, 'Pregunta', 'test-key'),
          throwsA(
            isA<StarterAiFailure>()
                .having((e) => e.message, 'message', message)
                .having((e) => e.confirmedFailed, 'confirmedFailed', confirmed),
          ),
        );
      });
    }

    testWidgets('Enviar muestra el mensaje de $code', (tester) async {
      await _pump(
        tester,
        _PanelRepository(
          sendFailure: StarterAiFailure(message, confirmedFailed: false),
        ),
      );
      await _compose(tester);
      await _tap(tester, find.text('Enviar'));
      expect(find.text(message), findsOneWidget);
    });
  }

  testWidgets('El panel conserva la denegación en la carga inicial', (
    tester,
  ) async {
    await _pump(
      tester,
      _PanelRepository(
        statusFailure: StarterAiFailure(cases[1].$3, confirmedFailed: false),
      ),
    );
    expect(find.text(cases[1].$3), findsOneWidget);
    expect(
      find.textContaining('La ayuda incluida aún no está activada'),
      findsNothing,
    );
  });

  for (final confirmed in [true, false]) {
    testWidgets('Reintento sin editar después de 503: confirmado=$confirmed', (
      tester,
    ) async {
      final repository = _PanelRepository(
        sendFailure: StarterAiFailure(cases[3].$3, confirmedFailed: confirmed),
      );
      await _pump(tester, repository);
      await _compose(tester);
      await _tap(tester, find.text('Enviar'));
      await _tap(tester, find.text('Enviar'));
      expect(repository.operations, hasLength(2));
      expect(repository.operations[0] == repository.operations[1], !confirmed);
      expect(find.text(cases[3].$3), findsOneWidget);
    });
  }
}
