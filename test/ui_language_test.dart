import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/core/domain/portal_continuation.dart';
import 'package:vetdosis_pro/core/localization/ui_copy.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'support/fake_auth.dart';

void main() {
  test('URL locale is allowlisted and explicit local language wins', () {
    final english = Uri.parse('https://example.test/app/?lang=en&acceso=registro');
    expect(resolveUiLanguage(null, english), 'en');
    expect(resolveUiLanguage('es', english), 'es');
    expect(resolveUiLanguage('en', null), 'en');
    expect(resolveUiLanguage('junk', english), 'en');
    expect(resolveUiLanguage(null, Uri.parse('https://example.test/app/?lang=en&lang=es')), 'es');
    expect(resolveUiLanguage(null, Uri.parse('https://example.test/other/?lang=en')), 'es');
    expect(resolveUiLanguage(null, Uri.parse('http://example.test/app/?lang=en')), 'es');
    expect(resolveUiLanguage(null, null), 'es');
  });

  test('Registration return follows chosen locale without copying query or hash', () {
    final current = Uri.parse('https://example.test/app/?acceso=registro&lang=en#synthetic');
    expect(
      portalContinuationUri(current, PortalContinuation.registration, language: 'es').toString(),
      'https://example.test/bienvenida/registro/',
    );
    expect(
      portalContinuationUri(Uri.parse('https://example.test/app/'),
        PortalContinuation.registration, language: 'en').toString(),
      'https://example.test/en/welcome/registration/',
    );
  });

  test('Language survives reload and does not reset navigation or patient', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = SettingsRepository();
    final core = CoreViewModel(repo, const AppSettings(language: 'en'));
    addTearDown(core.dispose);
    core.navigate('Expediente', patientId: 'fake-patient', stayId: 'fake-stay');
    await core.updateSettings(palette: 2);
    expect((await SharedPreferences.getInstance()).containsKey('uiLanguage'), isFalse);
    await core.updateSettings(language: 'en');
    expect((await repo.load()).language, 'en');
    expect(core.screen, 'Expediente');
    expect(core.activityPatientId, 'fake-patient');
    expect(core.activityStayId, 'fake-stay');
    await core.updateSettings(brightness: 'dark');
    expect((await repo.load()).language, 'en');
    await core.updateSettings(language: 'es');
    expect((await repo.load()).language, 'es');
  });

  testWidgets('Welcome locale selector preserves registration form and values', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final repo = FakeAuth()..userId = null;
    final auth = AuthViewModel(repo);
    final settings = SettingsRepository();
    final core = CoreViewModel(settings, const AppSettings());
    addTearDown(() async {
      auth.dispose();
      core.dispose();
      await repo.controller.close();
    });
    await auth.start();
    await tester.pumpWidget(VetDosisApp(model: core, auth: auth, requireAuth: true));
    expect(find.text('Bienvenido a VetDosis'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'English'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to VetDosis'), findsOneWidget);
    expect(find.text(uiEnglishScopeNotice), findsOneWidget);
    final registration = find.text('Create account');
    final welcomeScroll = find.descendant(
      of: find.byType(ListView).first,
      matching: find.byType(Scrollable),
    ).first;
    await tester.scrollUntilVisible(registration.hitTestable(), 100,
      scrollable: welcomeScroll);
    await tester.pumpAndSettle();
    expect(registration.hitTestable(), findsOneWidget);
    await tester.tap(registration.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('User registration'), findsOneWidget);
    final email = find.byType(TextFormField).first;
    await tester.ensureVisible(email);
    await tester.enterText(email, 'student@example.test');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    final spanish = find.widgetWithText(ChoiceChip, 'Español');
    await tester.scrollUntilVisible(spanish.hitTestable(), -100,
      scrollable: find.descendant(
        of: find.byType(ListView).first,
        matching: find.byType(Scrollable),
      ).first);
    await tester.pumpAndSettle();
    expect(spanish.hitTestable(), findsOneWidget);
    await tester.tap(spanish.hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Registro de usuario'), findsOneWidget);
    expect(tester.widget<TextFormField>(find.byType(TextFormField).first).controller?.text,
      'student@example.test');
    expect(auth.signedIn, isFalse);
    expect(repo.registrationCalls, 0);
    expect((await settings.load()).language, 'es');
    expect(tester.takeException(), isNull);
  });
}
