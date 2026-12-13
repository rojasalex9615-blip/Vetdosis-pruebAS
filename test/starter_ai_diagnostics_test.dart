import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vetdosis_pro/modules/ai/data/supabase_ai_repository.dart';
import 'package:vetdosis_pro/modules/ai/presentation/starter_help_panel.dart';

import 'ai_plans_test.dart' show AiFake;

typedef ResponseBody = ({int status, Map<String, dynamic> data});

const _ready = (
  status: 200,
  data: <String, dynamic>{
    'enabled': true,
    'provider': 'zai',
    'model': 'glm-4.7-flash',
    'limit': 5,
    'used': 0,
  },
);

SupabaseAiRepository _repository(
  ResponseBody Function(Map<String, dynamic>) handle,
) => SupabaseAiRepository(
  SupabaseClient(
    'https://synthetic.invalid',
    'synthetic',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      final result = handle(jsonDecode(request.body) as Map<String, dynamic>);
      return http.Response(
        jsonEncode(result.data),
        result.status,
        headers: const {'content-type': 'application/json'},
      );
    }),
  ),
);

Future<void> _pump(WidgetTester tester, SupabaseAiRepository repository) async {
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
    testWidgets('Enviar muestra el mensaje de $code', (tester) async {
      await _pump(
        tester,
        _repository((body) {
          if (body['action'] == 'status') return _ready;
          return (status: status, data: {'error': code});
        }),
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
      _repository((_) => (status: 403, data: {'error': 'access_denied'})),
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
      final operations = <String>[];
      await _pump(
        tester,
        _repository((body) {
          if (body['action'] == 'status') return _ready;
          operations.add(body['operation'] as String);
          return (
            status: 503,
            data: {
              'error': 'starter_ai_unavailable',
              if (confirmed) 'request_failed': true,
            },
          );
        }),
      );
      await _compose(tester);
      await _tap(tester, find.text('Enviar'));
      await _tap(tester, find.text('Enviar'));
      expect(operations, hasLength(2));
      expect(operations[0] == operations[1], !confirmed);
      expect(find.text(cases[3].$3), findsOneWidget);
    });
  }
}
