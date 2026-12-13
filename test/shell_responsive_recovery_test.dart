import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/core/widgets/screen_title.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'support/fake_auth.dart';

void main() {
  testWidgets(
    '320 dp enlarged shell reserves title space and keeps the ray outside content',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(320, 1100);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = FakeAuth()
        ..rows = [
          const ClinicMembership(
            clinicId: 'a',
            clinicName: 'QA',
            userId: 'user-a',
            role: ClinicRole.admin,
          ),
        ];
      final auth = AuthViewModel(repository);
      await auth.start();
      final core = CoreViewModel(
        SettingsRepository(),
        const AppSettings(visualStyle: 'neu'),
      );
      core.navigate('Cálculos');
      await tester.pumpWidget(
        MaterialApp(
          theme: VetDosisApp(model: core).theme(Brightness.dark),
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 1100),
              textScaler: TextScaler.linear(2),
            ),
            child: CoreShell(model: core, auth: auth),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final title = find.byType(ScreenTitle);
      expect(tester.getSize(title).width, greaterThan(180));
      expect(find.byTooltip('Buscar en la clínica'), findsOneWidget);
      expect(find.byTooltip('Mi cuenta y clínicas'), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).labelBehavior,
        NavigationDestinationLabelBehavior.alwaysHide,
      );
      final ray = find.byType(FloatingActionButton);
      expect(ray, findsOneWidget);
      expect(
        tester.getBottomLeft(find.byType(ListView).first).dy,
        lessThanOrEqualTo(tester.getTopLeft(ray).dy),
      );
      await tester.pumpWidget(const SizedBox());
      core.dispose();
      auth.dispose();
      await repository.controller.close();
    },
  );

  testWidgets(
    'search invalidation clears the old context and can reopen with fresh permissions',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repository = FakeAuth();
      final auth = AuthViewModel(repository);
      await auth.start();
      final core = CoreViewModel(SettingsRepository(), const AppSettings());
      await tester.pumpWidget(
        MaterialApp(
          home: CoreShell(model: core, auth: auth),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Buscar en la clínica'));
      await tester.pumpAndSettle();
      await auth.refresh(background: true);
      await tester.pumpAndSettle();
      expect(find.text('Reabrir búsqueda'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text('Reabrir búsqueda'));
      await tester.pumpAndSettle();
      expect(find.text('Reabrir búsqueda'), findsNothing);
      expect(find.byType(TextField), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      await tester.pumpWidget(const SizedBox());
      core.dispose();
      auth.dispose();
      await repository.controller.close();
    },
  );
}
