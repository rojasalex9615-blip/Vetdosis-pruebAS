import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';

import 'support/fake_auth.dart';

/// El boton del rayo (accesos rapidos) no puede tapar contenido que se lee o
/// se pulsa. En Caja, Escaner y Exoticos se retira; en el resto sigue.
void main() {
  testWidgets('el rayo no se pinta en Caja, Escaner ni Exoticos', (t) async {
    SharedPreferences.setMockInitialValues({});
    final repo = FakeAuth()
      ..rows = [
        const ClinicMembership(
          clinicId: 'a',
          userId: 'user-a',
          role: ClinicRole.admin,
          clinicName: 'DEMO',
        ),
      ];
    final auth = AuthViewModel(repo);
    await auth.start();
    final core = CoreViewModel(SettingsRepository(), const AppSettings());

    await t.pumpWidget(VetDosisApp(model: core, auth: auth));
    await t.pumpAndSettle();

    for (final screen in [
      'Caja',
      'Escanear producto',
      'Exóticos',
      'Dashboard Exóticos',
    ]) {
      core.navigate(screen);
      await t.pumpAndSettle();
      expect(
        find.byType(FloatingActionButton),
        findsNothing,
        reason: 'El rayo no debe tapar $screen',
      );
      expect(t.takeException(), isNull);
    }

    core.navigate('Inventario');
    await t.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsOneWidget);

    final bar = t.getRect(find.byType(NavigationBar));
    final shortcut = t.getRect(find.byType(FloatingActionButton));
    expect(shortcut.top, greaterThanOrEqualTo(bar.top));
    expect(shortcut.bottom, lessThanOrEqualTo(bar.bottom));
    expect(shortcut.left, greaterThanOrEqualTo(bar.right));

    core.navigate('Hospitalización');
    await t.pumpAndSettle();
    final navigation = t.widget<NavigationBar>(find.byType(NavigationBar));
    final selected =
        navigation.destinations[navigation.selectedIndex]
            as NavigationDestination;
    expect(selected.label, 'Pacientes');
    await t.pumpWidget(const SizedBox());
    core.dispose();
    auth.dispose();
    await repo.controller.close();
  });
}
