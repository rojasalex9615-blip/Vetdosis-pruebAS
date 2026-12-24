import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/widgets/paw_refresh.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/dashboard_view_model.dart';
import 'package:vetdosis_pro/modules/dashboard/presentation/dashboard_screen.dart';
import 'dashboard_test.dart' show Agenda, member;

void main() {
  testWidgets(
    'Deslizar en Inicio vuelve a consultar el resumen de la clínica activa',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final repo = Agenda();
      final user = member(ClinicRole.admin);
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PawRefresh(
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  DashboardScreen(
                    model: DashboardViewModel(member: user, operations: repo),
                    onNavigate: (_) {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(repo.clinic, user.clinicId);
      repo.clinic = null;
      final gesture = await t.startGesture(const Offset(150, 80));
      await gesture.moveBy(const Offset(0, 25));
      await t.pump();
      await gesture.moveBy(const Offset(0, 400));
      await t.pump();
      expect(find.text('Suelta para actualizar'), findsOneWidget);
      await gesture.up();
      await t.pumpAndSettle();
      expect(repo.clinic, user.clinicId);
      expect(find.text('Actualizando…'), findsNothing);
      await t.pumpWidget(const SizedBox());
    },
  );
}
