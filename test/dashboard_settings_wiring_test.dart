import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/domain/module_access.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/dashboard/domain/dashboard_preferences.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/dashboard_preferences_screen.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/dashboard_screen.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/home_pilot.dart';
import 'module_navigation_dashboard_test.dart' show contract;
import 'support/fake_auth.dart' as fixture;

void main() {
  testWidgets('Ajustes and Inicio use the same isolated dashboard area', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final repository = fixture.FakeAuth();
    final auth = AuthViewModel(repository);
    await auth.start();
    final member = auth.active!;
    final core = CoreViewModel(SettingsRepository(), const AppSettings());
    final access = ModuleAccess.read(contract(enabled: 'inventory'));
    Widget app() => MaterialApp(
      home: CoreShell(model: core, auth: auth, moduleAccess: access),
    );

    Future<void> show(String page) async {
      core.navigate(page);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
    }

    Future<DashboardPreferencesScreen> openEditor() async {
      await show('Ajustes');
      final tile = find.widgetWithText(ListTile, 'Mi dashboard');
      expect(tile, findsOneWidget);
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      return tester.widget<DashboardPreferencesScreen>(
        find.byType(DashboardPreferencesScreen),
      );
    }

    Finder inventorySwitch() => find.descendant(
      of: find.byKey(const ValueKey('inventory')),
      matching: find.byType(SwitchListTile),
    );

    final small = await openEditor();
    expect(small.areaId, 'small');
    expect(small.member.userId, member.userId);
    expect(small.member.clinicId, member.clinicId);
    expect(small.member.role, member.role);
    expect(small.eligibleModules.map((m) => m.id).toSet(),
        {'inventory', 'scanner'});
    expect(tester.widget<SwitchListTile>(inventorySwitch()).value, isTrue);
    await tester.tap(inventorySwitch());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.byType(DashboardPreferencesScreen), findsNothing);

    await show('Inicio');
    expect(tester.widget<DashboardScreen>(find.byType(DashboardScreen)).areaId,
        'small');
    expect(tester.widget<HomeModuleGrid>(find.byType(HomeModuleGrid))
        .actions.any((a) => a.$2 == 'Inventario'), isFalse);

    core.selectBranch(ClinicalBranch.management);
    final shared = await openEditor();
    expect(shared.areaId, 'shared');
    expect(tester.widget<SwitchListTile>(inventorySwitch()).value, isTrue);
    await tester.tap(find.text('Restablecer'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('patients')), findsNothing);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    await show('Inicio');
    expect(tester.widget<DashboardScreen>(find.byType(DashboardScreen)).areaId,
        'shared');
    final sharedGrid = tester.widget<HomeModuleGrid>(find.byType(HomeModuleGrid));
    expect(sharedGrid.actions.any((a) => a.$2 == 'Inventario'), isTrue);
    expect(sharedGrid.actions.any((a) => a.$2 == 'Pacientes'), isFalse);

    final store = LocalDashboardPreferencesStore();
    final ids = dashboardHomeModules.map((m) => m.id).toList();
    final savedSmall = await store.read(
      scope: dashboardPreferencesScope(member, 'small'),
      moduleIds: ids,
    );
    final savedShared = await store.read(
      scope: dashboardPreferencesScope(member, 'shared'),
      moduleIds: ids,
    );
    expect(savedSmall.hidden, contains('inventory'));
    expect(savedShared.hidden, isNot(contains('inventory')));
    core.selectBranch(ClinicalBranch.small);
    await show('Inicio');
    expect(tester.widget<HomeModuleGrid>(find.byType(HomeModuleGrid))
        .actions.any((a) => a.$2 == 'Inventario'), isFalse);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    core.dispose();
    auth.dispose();
    await repository.controller.close();
  });

  testWidgets('dashboard editor stays hidden without eligible access or area', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final repository = fixture.FakeAuth();
    final auth = AuthViewModel(repository);
    await auth.start();
    final core = CoreViewModel(SettingsRepository(), const AppSettings());
    final granted = ModuleAccess.read(contract(enabled: 'inventory'));

    Future<void> show(ModuleAccess access, ClinicalBranch area) async {
      core.selectBranch(area);
      core.navigate('Ajustes');
      await tester.pumpWidget(MaterialApp(
        home: CoreShell(model: core, auth: auth, moduleAccess: access),
      ));
      await tester.pumpAndSettle();
    }

    await show(granted, ClinicalBranch.small);
    expect(find.widgetWithText(ListTile, 'Mi dashboard'), findsOneWidget);
    await show(ModuleAccess.denied, ClinicalBranch.small);
    expect(find.widgetWithText(ListTile, 'Mi dashboard'), findsNothing);
    await show(granted, ClinicalBranch.exotic);
    expect(find.widgetWithText(ListTile, 'Mi dashboard'), findsNothing);
    await show(granted, ClinicalBranch.production);
    expect(find.widgetWithText(ListTile, 'Mi dashboard'), findsNothing);

    final reviewerRepository = fixture.FakeAuth()
      ..rows = [
        const ClinicMembership(
          clinicId: 'a',
          clinicName: 'Clínica A',
          userId: 'user-a',
          role: ClinicRole.revisor,
        ),
      ];
    final reviewer = AuthViewModel(reviewerRepository);
    await reviewer.start();
    expect(reviewer.active?.role, ClinicRole.revisor);
    core.selectBranch(ClinicalBranch.small);
    expect(CoreShell(model: core, auth: reviewer, moduleAccess: granted)
        .canCustomizeDashboard, isFalse);
    expect(CoreShell(model: core, moduleAccess: granted)
        .canCustomizeDashboard, isFalse);

    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    core.dispose();
    auth.dispose();
    reviewer.dispose();
    await repository.controller.close();
    await reviewerRepository.controller.close();
  });
}
