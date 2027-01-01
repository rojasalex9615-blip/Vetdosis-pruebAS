import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vetdosis_pro/modules/ai/domain/ai_repository.dart';
import 'package:vetdosis_pro/modules/ai/data/supabase_ai_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_draft.dart';
import 'package:vetdosis_pro/modules/ai/domain/local_action.dart';

void main() {
  test('model action gateway is blocked by default, including direct stale callers', () async {
    var calls = 0;
    final client = SupabaseClient(
      'https://synthetic.invalid', 'synthetic',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        calls++;
        expect(request.url.path, endsWith(modelActionBridgeBetaEnabled ? '/ai-action-gateway-beta' : '/ai-action-gateway-qa'));
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['personal'], isFalse);
        expect(body['team'], isFalse);
        expect(body['consent'], isTrue);
        expect(body['message'], modelActionBridgeBetaEnabled ? betaActionIntent['reference'] : 'synthetic');
        return http.Response(jsonEncode({'state': 'done', 'proposed_action': 'reference'}), 200,
          headers: const {'content-type': 'application/json'});
      }),
    );
    addTearDown(client.dispose);
    final result = await SupabaseAiRepository(client).proposeAction(
      'chat', 'connection', 'model', 'synthetic', 'operation',
      true, true, 'reference',
    );
    expect(calls, modelActionBridgeEnabled ? 1 : 0);
    expect(result, modelActionBridgeEnabled ? 'reference' : isNull);
  });

  test('public intents have no user-entered parameters or unsupported actions', () {
    expect(betaActionIntent.keys.toSet(), {'patient_intake','agenda','book','reference','brand','calculations'});
    expect(betaActionIntent['prescription'], isNull);
    expect(betaActionIntent['dose'], isNull);
  });

  test('natural explicit registration opens draft fields', () {
    const input = 'Abre el formulario de registro de un paciente nuevo llamado Toby, canino, macho, Labrador';
    expect(PatientDraft.isCommand(input), isTrue);
    final draft = PatientDraft.parse(input);
    expect(draft.name, 'Toby');
    expect(draft.species, 'canino');
    expect(draft.sex, 'macho');
    expect(draft.breed, 'Labrador');
  });
  test('medical discharge is not registration', () {
    expect(PatientDraft.isCommand('Da de alta médica a Toby'), isFalse);
    expect(PatientDraft.isCommand('¿Cómo doy de alta a Toby?'), isFalse);
  });
  test('existing explicit catalog and calculator navigation', () {
    expect(LocalAction.parse('Busca principio activo meloxicam')?.target, LocalTarget.reference);
    expect(LocalAction.parse('Busca marca ejemplo')?.target, LocalTarget.brand);
    expect(LocalAction.parse('Abre las calculadoras')?.target, LocalTarget.calculations);
  });
}
