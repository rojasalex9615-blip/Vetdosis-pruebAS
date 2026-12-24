import 'package:vetdosis_pro/modules/welcome/presentation/public_welcome_screen.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'support/fake_auth.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';

void main() {
  late FakeAuth repo;
  late AuthViewModel model;
  setUp(() {
    repo = FakeAuth();
    model = AuthViewModel(repo);
  });
  tearDown(() async {
    model.dispose();
    await repo.controller.close();
  });
  for (final fails in [false, true]) {
    testWidgets('Registration confirmation dialog (failure: $fails)', (
      tester,
    ) async {
      repo.userId = null;
      if (fails) repo.registrationFailure = StateError('synthetic failure');
      await model.start();
      await tester.pumpWidget(
        MaterialApp(
          home: PublicWelcomeScreen(auth: model, initialAccess: 'registro'),
        ),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.scrollUntilVisible(
        fields.first,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(fields.first, 'registration@example.test');
      await tester.scrollUntilVisible(
        fields.at(1),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(fields.at(1), 'test-password');
      await tester.scrollUntilVisible(
        find.text('Crear cuenta'),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Crear cuenta'));
      await tester.pumpAndSettle();
      expect(repo.registrationCalls, 1);
      expect(model.signedIn, isFalse);
      final notice = find.byKey(const Key('registration_confirmation_notice'));
      if (fails) {
        expect(notice, findsNothing);
        expect(model.error, isNotNull);
      } else {
        expect(notice, findsOneWidget);
        expect(find.descendant(of: notice, matching: find.text('Revisa tu correo')), findsOneWidget);
        await tester.tap(find.text('Entendido'));
        await tester.pumpAndSettle();
        expect(notice, findsNothing);
        expect(find.text('Registro de usuario'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }
  test('Registration reports success without claiming confirmation', () async {
    repo.userId = null;
    expect(await model.register('user@example.test', 'password'), isTrue);
    expect(repo.registrationCalls, 1);
    expect(model.signedIn, isFalse);
    expect(model.message, contains('Revisa tu correo'));
  });
  test('Registration failure or busy submission cannot trigger a redirect', () async {
    repo.userId = null;
    repo.registrationFailure = StateError('synthetic failure');
    expect(await model.register('user@example.test', 'password'), isFalse);
    expect(model.error, isNotNull);
    model.busy = true;
    expect(await model.register('user@example.test', 'password'), isFalse);
    expect(repo.registrationCalls, 1);
  });
  test(
    'El rol viene del servidor; auxiliar no puede generar invitación',
    () async {
      await model.start();
      expect(model.active?.role, ClinicRole.auxiliar);
      await model.invite('member@example.test', ClinicRole.admin);
      expect(repo.inviteCalls, 0);
      expect(model.error, isNotNull);
    },
  );
  test('Fallo de acceso elimina la clínica anterior', () async {
    await model.start();
    repo.failRead = true;
    await model.refresh();
    expect(model.active, isNull);
    expect(model.memberships, isEmpty);
    expect(model.error, isNotNull);
  });
  test('Lectura antigua no restaura acceso después de cerrar sesión', () async {
    await model.start();
    repo.pending = Completer<List<ClinicMembership>>();
    final oldRead = model.refresh();
    final pending = repo.pending!;
    repo.pending = null;
    await model.signOut();
    pending.complete([member]);
    await oldRead;
    expect(model.signedIn, isFalse);
    expect(model.active, isNull);
  });
  test('Lectura antigua no restaura acceso después de cerrar sesión', () async {
    await model.start();
    repo.pending = Completer<List<ClinicMembership>>();
    final oldRead = model.refresh();
    final pending = repo.pending!;
    repo.pending = null;
    await model.signOut();
    pending.complete([member]);
    await oldRead;
    expect(model.signedIn, isFalse);
    expect(model.active, isNull);
  });
  test(
    'Un evento de sesión no vacía la clínica activa ni el apartado',
    () async {
      await model.start();
      expect(model.active, isNotNull);
      final before = model.active;
      // La renovación del token llega como evento del stream. Antes vaciaba
      // `active` y el armazón volvía a la pantalla de acceso.
      repo.controller.add(null);
      await pumpEventQueue();
      expect(model.active, same(before));
      expect(model.signedIn, isTrue);
    },
  );
  test('Rol desconocido falla sin sustituir por admin', () {
    expect(() => ClinicRole.parse('superuser'), throwsFormatException);
  });
  test(
    'Credenciales inválidas muestran un error específico y seguro',
    () async {
      repo.userId = null;
      repo.signInFailure = AuthException(
        'Invalid login credentials',
        code: 'invalid_credentials',
      );
      await model.start();
      await model.signIn('user@example.test', 'wrong-password');
      expect(model.error, 'El correo o la contraseña no son correctos.');
      expect(model.signedIn, isFalse);
      expect(model.error, isNot(contains('Invalid login credentials')));
    },
  );
  test(
    'Errores de autenticación desconocidos no exponen el mensaje del servidor',
    () async {
      repo.userId = null;
      repo.signInFailure = AuthException(
        'internal detail must not reach the UI',
        code: 'unexpected_server_error',
      );
      await model.start();
      await model.signIn('user@example.test', 'password');
      expect(
        model.error,
        'El servicio de acceso devolvió un error. Inténtalo más tarde.',
      );
      expect(model.error, isNot(contains('internal detail')));
    },
  );
  test(
    'Clave de acceso inválida (HTTP 401) muestra el mensaje de configuración',
    () async {
      repo.userId = null;
      repo.signInFailure = AuthApiException(
        'Invalid API key',
        statusCode: '401',
      );
      await model.start();
      await model.signIn('user@example.test', 'password');
      expect(
        model.error,
        'La app no está bien conectada con el servidor (clave de acceso inválida). Vuelve a compilar la APK con la clave correcta.',
      );
      expect(model.signedIn, isFalse);
    },
  );
  test(
    'Errores de red durante el acceso muestran el mensaje de conexión',
    () async {
      repo.userId = null;
      repo.signInFailure = AuthRetryableFetchException(
        message: 'network unreachable',
      );
      await model.start();
      await model.signIn('user@example.test', 'password');
      expect(
        model.error,
        'No se pudo conectar con el servicio. Revisa tu conexión e inténtalo de nuevo.',
      );
      expect(model.signedIn, isFalse);
    },
  );
  for (final entry in ['ingresar', 'registro', 'desconocido']) {
    testWidgets('Entrada desde el portal web: $entry', (tester) async {
      repo.userId = null;
      await model.start();
      await tester.pumpWidget(
        MaterialApp(
          home: PublicWelcomeScreen(auth: model, initialAccess: entry),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text(switch (entry) {
          'registro' => 'Registro de usuario',
          'ingresar' => 'Inicio de sesión',
          _ => 'Bienvenido a VetDosis',
        }),
        findsOneWidget,
      );
      if (entry != 'desconocido') {
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Bienvenido a VetDosis'), findsOneWidget);
      }
      expect(model.signedIn, isFalse);
    });
  }

  testWidgets(
    'Sin conexión configurada no aparece la clínica ni roles elegibles',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        VetDosisApp(
          model: CoreViewModel(SettingsRepository(), const AppSettings()),
          requireAuth: true,
        ),
      );
      expect(find.text('Bienvenido a VetDosis'), findsOneWidget);
      expect(find.text('Cálculo rápido'), findsNothing);
      expect(find.byType(DropdownButtonFormField<ClinicRole>), findsNothing);
    },
  );
  testWidgets('El teclado avanza a contraseña y permite ingresar', (
    tester,
  ) async {
    repo.userId = null;
    await model.start();
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      VetDosisApp(
        model: CoreViewModel(SettingsRepository(), const AppSettings()),
        auth: model,
        requireAuth: true,
      ),
    );
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'test@example.test',
    );
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<EditableText>(find.byType(EditableText).last)
          .focusNode
          .hasFocus,
      isTrue,
    );
    tester.testTextInput.enterText('test-password');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(model.signedIn, isTrue);
  });

  testWidgets('Login valida datos antes de enviar', (tester) async {
    repo.userId = null;
    await model.start();
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      VetDosisApp(
        model: CoreViewModel(SettingsRepository(), const AppSettings()),
        auth: model,
        requireAuth: true,
      ),
    );
    expect(find.text('Continuar con Google'), findsNothing);
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byTooltip('Mostrar contraseña'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mostrar contraseña'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Ocultar contraseña'), findsOneWidget);
    await tester.tap(find.byTooltip('Ocultar contraseña'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Ingresar'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Ingresar'));
    await tester.pumpAndSettle();
    expect(find.text('Ingresa un correo válido'), findsOneWidget);
    expect(model.signedIn, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bienvenida muestra planes y abre registro directamente', (
    tester,
  ) async {
    repo.userId = null;
    await model.start();
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      VetDosisApp(
        model: CoreViewModel(SettingsRepository(), const AppSettings()),
        auth: model,
        requireAuth: true,
      ),
    );
    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('Individual'), findsOneWidget);
    expect(find.text('Clínica'), findsOneWidget);
    await tester.tap(find.text('Anterior'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anterior'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Crear cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear cuenta'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Crear cuenta'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Crear cuenta'), findsOneWidget);
    expect(find.text('Correo electrónico'), findsOneWidget);
  });
}
