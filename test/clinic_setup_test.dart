import 'support/fake_auth.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_setup.dart';
import 'package:vetdosis_pro/modules/auth/domain/personal_profile.dart';
import 'package:vetdosis_pro/modules/auth/domain/personal_profile_repository.dart';
import 'package:vetdosis_pro/modules/auth/presentation/clinic_setup_card.dart';
import 'package:vetdosis_pro/modules/clinic_experience/domain/clinic_experience.dart';
import 'package:vetdosis_pro/modules/clinic_experience/domain/clinic_experience_repository.dart';
import 'package:vetdosis_pro/modules/clinic_experience/data/supabase_clinic_experience_repository.dart';
import 'package:vetdosis_pro/modules/forms/domain/form_repository.dart';
import 'package:vetdosis_pro/modules/welcome/domain/product_catalog.dart';

class Profiles extends Fake implements PersonalProfileRepository {
  PersonalProfile value = const PersonalProfile(
    userId: 'u',
    revision: 3,
    phone: 'private',
  );
  @override
  Future<PersonalProfile?> read(String userId) async => value;
  @override
  Future<PersonalProfile> save(PersonalProfile profile) async =>
      value = profile;
}

class Forms extends Fake implements FormRepository {
  Map<String, dynamic> brand = {'header': 'Clínica', 'include_logo': true};
  @override
  Future<Map<String, dynamic>> branding(String clinicId) async => brand;
  @override
  Future<void> saveBranding(
    String clinicId,
    Map<String, dynamic> branding,
  ) async {
    brand = branding;
  }
}

class Areas extends Fake implements ClinicExperienceRepository {
  ClinicExperience? saved;
  @override
  Future<ClinicExperience> read(String clinicId) async =>
      ClinicExperience.defaults();
  @override
  Future<ClinicExperience> save(
    String clinicId,
    ClinicExperience value,
  ) async => saved = value;
}

void main() {
  const details = (
    clinic: 'Clínica',
    name: 'Ana',
    city: '',
    whatsapp: '',
    areas: {'small'},
    admin: true,
  );
  test(
    'Crear dos veces usa un solo alta y respeta el perfil y membrete',
    () async {
      final auth = FakeAuth()..rows = [];
      final profiles = Profiles();
      final forms = Forms();
      final areas = Areas();
      var calls = 0;
      final setup = ClinicSetup(
        (name) async {
          calls++;
          auth.rows = [member];
          return member.clinicId;
        },
        profiles,
        forms,
        areas,
        () => null,
      );
      final model = AuthViewModel(auth, clinicSetup: setup);
      addTearDown(model.dispose);
      await model.start();
      final profile = PersonalProfile(
        userId: member.userId,
        displayName: 'Ana',
      );
      await Future.wait([
        for (var i = 0; i < 2; i++)
          model.registerClinic(
            details,
            profile,
            (pending) => expect(pending, isEmpty),
          ),
      ]);
      expect(calls, 1);
      expect(model.active, member);
      expect(areas.saved!.workAreas, {'small'});
      expect(forms.brand['header'], 'Clínica');
      expect(profiles.value.displayName, isEmpty);
    },
  );
  test('Un cambio de sesión cancela escrituras pendientes', () async {
    final profiles = Profiles();
    final forms = Forms();
    final areas = Areas();
    final setup = ClinicSetup(
      (_) async => 'id',
      profiles,
      forms,
      areas,
      () => null,
    );
    await setup.configure('id', details, profiles.value, () => false);
    expect(areas.saved, isNull);
    expect(profiles.value.displayName, isEmpty);
  });
  testWidgets('Datos antes de áreas, validación y regreso sin perder datos', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final profiles = Profiles();
    final forms = Forms();
    final areas = Areas();
    final setup = ClinicSetup(
      (_) async => 'id',
      profiles,
      forms,
      areas,
      () => 'Ana',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ClinicSetupCard(
              userId: 'u',
              setup: setup,
              busy: false,
              submit: (details, profile, report) async {
                report(
                  await setup.configure('id', details, profile, () => true),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> tap(String text) async {
      final button = find.text(text);
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Producción'), findsNothing);
    await tap('Continuar');
    expect(find.textContaining('dos caracteres'), findsOneWidget);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Clínica');
    await tester.enterText(fields.at(2), 'Ocotlán');
    await tester.enterText(fields.at(3), '1');
    await tap('Continuar');
    expect(find.textContaining('10 dígitos'), findsOneWidget);
    await tester.enterText(fields.at(3), '33 1234 5678');
    await tap('Continuar');
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Crear clínica'),
          )
          .onPressed,
      isNull,
    );
    await tap('Producción');
    await tap('Editar datos');
    expect(find.text('Ocotlán'), findsOneWidget);
    await tap('Continuar');
    await tap('Crear clínica');
    expect(areas.saved!.workAreas, {'production'});
    expect(forms.brand['header'], 'Clínica\nOcotlán\nWhatsApp +523312345678');
    expect(forms.brand['include_logo'], true);
    expect(profiles.value.displayName, 'Ana');
    expect(profiles.value.phone, 'private');
    expect(profiles.value.revision, 3);
    expect(tester.takeException(), isNull);
  });

  test('Áreas locales aisladas por clínica y usuario', () async {
    SharedPreferences.setMockInitialValues({});
    final value = ClinicExperience.defaults();
    await DeviceAreas(
      'a',
      '1',
    ).write(value.copy(workAreas: {'exotic'}, includeAdmin: false));
    expect((await DeviceAreas('a', '1').apply(value)).workAreas, {'exotic'});
    expect(
      (await DeviceAreas('b', '1').apply(value)).workAreas,
      value.workAreas,
    );
    expect(
      (await DeviceAreas('a', '2').apply(value)).workAreas,
      value.workAreas,
    );
  });
  test('Funciones presentes fuera de la hoja de ruta', () {
    expect(
      comingSoonFeatures.any(
        (f) => f.$1.contains('RPBI') || f.$1.contains('urgencias'),
      ),
      isFalse,
    );
  });
}
