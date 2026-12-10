import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/offline/data/local_store.dart';
import 'package:vetdosis_pro/modules/pending/presentation/pending_center_screen.dart';
import 'support/fake_auth.dart';

void main() {
  testWidgets(
    'drawer opens pending projection with current clinic and cached access',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final db = (await tester.runAsync(
        () => databaseFactoryMemory.openDatabase('pending-wiring'),
      ))!;
      final store = LocalStore(db);
      final repo = FakeAuth();
      final auth = AuthViewModel(repo, cache: store, syncStore: store);
      await tester.runAsync(auth.start);
      final model = CoreViewModel(SettingsRepository(), const AppSettings());
      await tester.pumpWidget(
        MaterialApp(
          home: CoreShell(model: model, auth: auth),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Centro de pendientes'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await Future<void>.delayed(Duration.zero);
      });
      await tester.pumpAndSettle();
      expect(find.byType(PendingCenterScreen), findsOneWidget);
      expect(find.text('Clínica A'), findsOneWidget);
      expect(
        find.text('No hay pendientes en las fuentes y filtros consultados.'),
        findsOneWidget,
      );
      expect(
        find.textContaining('No se pudo verificar el acceso'),
        findsNothing,
      );
      await tester.pumpWidget(const SizedBox());
      model.dispose();
      auth.dispose();
      await repo.controller.close();
      await tester.runAsync(db.close);
    },
  );
}
