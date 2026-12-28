import 'package:vetdosis_pro/vet_ui/vet_components.dart';
import 'package:vetdosis_pro/modules/core/presentation/section_menu.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/clinic_experience/presentation/clinic_experience_screen.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/home_pilot.dart';
import 'clinic_experience_test.dart'
    show FakeExperienceRepository, administrator;
import 'support/fake_auth.dart';

void main() {
  testWidgets('work area groups stay available outside the drawer', (t) async {
    Widget screen(bool hide) => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SectionMenu(
            onNavigate: (_) {},
            workAreas: const {'production', 'exotic'},
            hideWorkAreaGroups: hide,
          ),
        ),
      ),
    );
    await t.pumpWidget(screen(false));
    expect(find.text('Producción animal'), findsOneWidget);
    expect(find.text('Exóticos y silvestres'), findsOneWidget);
    await t.pumpWidget(screen(true));
    expect(find.text('Producción animal'), findsNothing);
    expect(find.text('Exóticos y silvestres'), findsNothing);
    expect(find.text('Cuenta y ajustes'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'home selector only offers enabled lines and reports an empty selection',
    (t) async {
      ClinicalBranch? picked;
      Widget screen(Set<String> areas) => MaterialApp(
        home: Scaffold(
          body: HomePracticeSelector(
            selected: ClinicalBranch.management,
            workAreas: areas,
            onChanged: (v) => picked = v,
          ),
        ),
      );
      await t.pumpWidget(screen({'production'}));
      expect(find.text('Pequeñas especies'), findsNothing);
      expect(find.text('Exóticos / Silvestres'), findsNothing);
      await t.tap(find.text('Producción y grandes especies'));
      expect(picked, ClinicalBranch.production);
      await t.pumpWidget(screen({}));
      expect(
        find.textContaining('Activa una línea en Ajustes'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'drawer filters disabled work areas but keeps settings reachable',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final repo = FakeAuth()
        ..userId = administrator.userId
        ..rows = [administrator];
      final auth = AuthViewModel(repo);
      await auth.start();
      final core = CoreViewModel(
        SettingsRepository(),
        const AppSettings(workAreas: {'small'}),
      );
      await t.pumpWidget(VetDosisApp(model: core, auth: auth));
      await t.pumpAndSettle();
      t.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
      await t.pumpAndSettle();
      final drawer = find.byType(Drawer);
      expect(
        find.descendant(
          of: drawer,
          matching: find.text('Producción y grandes especies'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: drawer,
          matching: find.text('Exóticos / Silvestres'),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: drawer, matching: find.text('Pequeñas especies')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: drawer, matching: find.text('Cuenta y ajustes')),
        findsOneWidget,
      );
      await t.pumpWidget(const SizedBox());
      core.dispose();
      auth.dispose();
      await repo.controller.close();
    },
  );
  testWidgets(
    'settings opens shared area/module editor instead of ineffective local switches',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final repo = FakeAuth()
        ..userId = administrator.userId
        ..rows = [administrator];
      final auth = AuthViewModel(repo);
      await auth.start();
      final config = FakeExperienceRepository();
      config.stored = config.stored.copy(workAreas: {'exotic'});
      final core = CoreViewModel(
        SettingsRepository(),
        const AppSettings(workAreas: {'small'}),
      );
      core.navigate('Ajustes');
      await t.pumpWidget(
        VetDosisApp(model: core, auth: auth, experienceRepository: config),
      );
      await t.pumpAndSettle();
      // La barra inferior también puede llevar la etiqueta Ajustes.
      expect(find.widgetWithText(AppBar, 'Ajustes'), findsOneWidget);
      expect(find.widgetWithText(VetCard, 'Ajustes'), findsNothing);
      final button = find.text('Configurar líneas y apartados');
      await t.scrollUntilVisible(
        button,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(
        find.widgetWithText(CheckboxListTile, 'Pequeñas especies'),
        findsNothing,
      );
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.byType(ClinicExperienceScreen), findsOneWidget);
      final exotic = find.widgetWithText(
        CheckboxListTile,
        'Exóticos y silvestres',
      );
      await t.scrollUntilVisible(
        exotic,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(t.widget<CheckboxListTile>(exotic).value, true);
      final small = find.widgetWithText(CheckboxListTile, 'Pequeñas especies');
      expect(t.widget<CheckboxListTile>(small).value, false);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      core.dispose();
      auth.dispose();
      await repo.controller.close();
    },
  );
}
