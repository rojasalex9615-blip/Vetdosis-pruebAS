import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vetdosis_pro/modules/auth/data/registration_confirmation_repository.dart';
import 'package:vetdosis_pro/modules/auth/domain/registration_confirmation.dart';
import 'package:vetdosis_pro/modules/auth/presentation/registration_confirmation_screen.dart';

const token = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
final qa = Uri.parse('https://$registrationQaHost$registrationConfirmationPath#token_hash=$token');

void main() {
  test('signup redirect is isolated to the exact QA beta web origin', () {
    const target = 'https://$registrationQaHost$registrationConfirmationPath';
    expect(qaRegistrationRedirect(
      Uri.parse('https://$registrationQaHost/app/?acceso=registro&lang=en'),
      'beta',
    ), target);
    for (final uri in [
      Uri.parse('https://vetdosis-pro.pages.dev/app/?acceso=registro'),
      Uri.parse('https://f1d0663f.$registrationQaHost/app/'),
      Uri.parse('http://$registrationQaHost/app/'),
      Uri.parse('https://$registrationQaHost:8443/app/'),
      Uri.parse('https://user@$registrationQaHost/app/'),
      Uri.parse('https://$registrationQaHost/planes/'),
    ]) {
      expect(qaRegistrationRedirect(uri, 'beta'), isNull);
    }
    expect(qaRegistrationRedirect(
      Uri.parse('https://$registrationQaHost/app/'), 'integration',
    ), isNull);
  });

  test('cold-start link is consumed once', () {
    final initial = RegistrationInitialLink(qa);
    expect(initial.take(), qa);
    expect(initial.take(), isNull);
  });

  test('accepts only the exact QA route and single opaque token', () {
    expect(registrationTokenHash(qa), token);
    for (final uri in [
      qa.replace(scheme: 'http'),
      qa.replace(host: 'other.example'),
      qa.replace(path: '/app/'),
      qa.replace(query: 'success=true'),
      qa.replace(fragment: 'success=true'),
      qa.replace(fragment: 'token_hash=$token&token_hash=$token'),
      qa.replace(fragment: 'token_hash=$token&access_token=fake'),
      qa.replace(fragment: 'token_hash=short'),
      qa.replace(userInfo: 'user'),
      qa.replace(port: 8443),
    ]) {
      expect(registrationTokenHash(uri), isNull);
    }
  });

  test('actual confirmation uses signup token; revokes only the fresh session', () async {
    final seen = <String>[];
    final client = MockClient((request) async {
      seen.add(request.url.path);
      expect(request.url.scheme, 'https');
      expect(request.url.host, 'wtrelwtztkddfktrfdpb.supabase.co');
      expect(request.headers['apikey'], 'sb_publishable_test');
      if (request.url.path == '/auth/v1/verify') {
        expect(jsonDecode(request.body), {'token_hash': token, 'type': 'signup'});
        expect(request.headers['Authorization'], isNull);
        return http.Response(jsonEncode({
          'user': {'email_confirmed_at': '2026-12-24T00:00:00Z'},
          'access_token': 'new-synthetic-session',
          'refresh_token': 'mock-refresh',
        }), 200);
      }
      expect(request.url.path, '/auth/v1/logout');
      expect(request.url.queryParameters['scope'], 'local');
      expect(request.headers['Authorization'], 'Bearer new-synthetic-session');
      return http.Response('', 204);
    });
    final repository = RegistrationConfirmationRepository(
      Uri.parse('https://wtrelwtztkddfktrfdpb.supabase.co'),
      'sb_publishable_test',
      client,
    );
    expect(await repository.verify(token), RegistrationConfirmationResult.confirmed);
    expect(seen, ['/auth/v1/verify', '/auth/v1/logout']);
    client.close();
  });

  test('no success if link expired, rate limited, or response unverified', () async {
    for (final status in [400, 429, 500, 200]) {
      int calls = 0;
      final client = MockClient((request) async {
        calls++;
        return http.Response('{}', status);
      });
      final repository = RegistrationConfirmationRepository(
        Uri.parse('https://wtrelwtztkddfktrfdpb.supabase.co'),
        'sb_publishable_test',
        client,
      );
      expect(
        await repository.verify(token),
        status == 400 ? RegistrationConfirmationResult.invalid : RegistrationConfirmationResult.retry,
      );
      expect(calls, 1);
      client.close();
    }
  });

  test('never requests an unrelated project', () async {
    final client = MockClient((_) async => throw StateError('unexpected request'));
    final repository = RegistrationConfirmationRepository(
      Uri.parse('https://untrusted.example'),
      'sb_publishable_test',
      client,
    );
    expect(await repository.verify(token), RegistrationConfirmationResult.unavailable);
    client.close();
  });

  testWidgets('shows success only after verified response; routes to login', (tester) async {
    int calls = 0;
    bool? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            result = await Navigator.of(context).push<bool>(MaterialPageRoute(
              builder: (_) => RegistrationConfirmationScreen(
                tokenHash: token,
                verify: (_) async {
                  calls++;
                  return RegistrationConfirmationResult.confirmed;
                },
              ),
            ));
          },
          child: const Text('Abrir'),
        ),
      )),
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(find.text('¡Registro exitoso!'), findsNothing);
    await tester.ensureVisible(find.text('Confirmar correo'));
    await tester.tap(find.text('Confirmar correo'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('¡Registro exitoso!'), findsOneWidget);
    await tester.ensureVisible(find.text('Iniciar sesión'));
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('native confirmation runs once without extra tap', (tester) async {
    int calls = 0;
    await tester.pumpWidget(MaterialApp(home: RegistrationConfirmationScreen(
      tokenHash: token,
      autoConfirm: true,
      verify: (_) async {
        calls++;
        return RegistrationConfirmationResult.confirmed;
      },
    )));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('¡Registro exitoso!'), findsOneWidget);
  });

  testWidgets('an invalid link cannot show success or attempt verification', (tester) async {
    await tester.pumpWidget(MaterialApp(home: RegistrationConfirmationScreen(
      tokenHash: null,
      verify: (_) async => throw StateError('must not call'),
    )));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo confirmar el correo'), findsOneWidget);
    expect(find.text('¡Registro exitoso!'), findsNothing);
    expect(find.text('Confirmar correo'), findsNothing);
  });
}
