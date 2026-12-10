import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/dashboard/domain/dashboard_preferences.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/dashboard_screen.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/dashboard_view_model.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/dashboard_preferences_screen.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/home_pilot.dart';

class _FixedDashboard extends DashboardViewModel {
  _FixedDashboard()
      : super(
          member: const ClinicMembership(
            clinicId: 'clinic-A',
            clinicName: 'Clínica A',
            userId: 'user-A',
            role: ClinicRole.admin,
          ),
        );

  @override
  Future<void> load({bool offline = false}) async {}
}

String _preferenceKey(String scope) =>
    'dashboard_home_preferences_v1_'
    '${base64Url.encode(utf8.encode(scope)).replaceAll('=', '')}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets(
    'dismissal does not apply a draft left in SharedPreferences cache',
    (tester) async {
      final member = const ClinicMembership(
        clinicId: 'clinic-A',
        clinicName: 'Clínica A',
        userId: 'user-A',
        role: ClinicRole.admin,
      );
      final scope = dashboardPreferencesScope(member, 'small');
      final model = _FixedDashboard();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DashboardScreen(
                model: model,
                onNavigate: (_) {},
                homePilot: true,
                areaId: 'small',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final gridBefore = tester.widget<HomeModuleGrid>(
        find.byType(HomeModuleGrid),
      );
      expect(gridBefore.actions.any((action) => action.$2 == 'Inventario'), isTrue);

      await tester.tap(find.text('Personalizar'));
      await tester.pumpAndSettle();
      expect(find.byType(DashboardPreferencesScreen), findsOneWidget);

      // Reproduce the SharedPreferences failure mode: the in-memory cache
      // contains a draft that was not confirmed as durable by the platform.
      final rejectedDraft = DashboardPreferences.defaults(
        dashboardHomeModules.map((module) => module.id).toList(),
      ).withVisibility('inventory', false);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_preferenceKey(scope), rejectedDraft.toJson());

      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      final gridAfter = tester.widget<HomeModuleGrid>(
        find.byType(HomeModuleGrid),
      );
      expect(
        gridAfter.actions.any((action) => action.$2 == 'Inventario'),
        isTrue,
        reason: 'A dismissed editor must not apply an unconfirmed cached draft.',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
