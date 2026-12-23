import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/core/widgets/glass_surface.dart';
import 'package:vetdosis_pro/core/widgets/screen_title.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'support/fake_auth.dart';

void main() {
  for (final (width, scale) in [(320.0, 2.0), (379.0, 1.0), (380.0, 1.0)]) {
    testWidgets('Inicio actions stay tappable at $width dp, scale $scale', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = Size(width, 750);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repository = FakeAuth()
        ..rows = [
          const ClinicMembership(
            clinicId: 'a',
            clinicName: 'Clínica ficticia de pruebas con nombre largo',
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
      core.navigate('Inicio');
      await tester.pumpWidget(
        MaterialApp(
          theme: VetDosisApp(model: core).theme(Brightness.light),
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 750),
              textScaler: TextScaler.linear(scale),
            ),
            child: CoreShell(model: core, auth: auth),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final search = find.byTooltip('Buscar en la clínica');
      final account = find.byTooltip('Mi cuenta y clínicas');
      final bell = find.byTooltip('Notificaciones, ninguna nueva');
      final compact = width < 380 || scale > 1.25;
      final searchPlate = find.byKey(const ValueKey('shell-search-plate'));
      final bellPlate = find.byKey(const ValueKey('shell-notice-plate'));
      expect(bellPlate, findsOneWidget);
      expect(tester.getSize(bellPlate), const Size(32, 32));
      expect(tester.getCenter(bellPlate), tester.getCenter(bell));
      expect(tester.getCenter(bellPlate).dy, tester.getCenter(account).dy);
      if (compact) {
        expect(search, findsNothing);
        expect(searchPlate, findsNothing);
        final mark = find.byKey(const ValueKey('compact-home-mark'));
        expect(mark, findsOneWidget);
        expect(
          tester.getCenter(mark).dy,
          closeTo(tester.getCenter(account).dy, 1),
        );
        expect(
          tester.getCenter(mark).dy,
          closeTo(tester.getCenter(bell).dy, 1),
        );
        expect(
          tester.getRect(mark).right,
          lessThan(tester.getRect(account).left),
        );
        final appBar = tester.widget<AppBar>(find.byType(AppBar));
        expect(appBar.bottom, isNull);
        expect(appBar.toolbarHeight, lessThan(85));
      } else {
        expect(searchPlate, findsOneWidget);
        expect(tester.getSize(searchPlate), const Size(32, 32));
        expect(tester.getCenter(searchPlate).dy, tester.getCenter(bell).dy);
      }
      final bounds = tester.getRect(find.byType(AppBar));
      final hitTargets = [if (!compact) search, account, bell].map((action) {
        expect(action.hitTestable(), findsOneWidget);
        final rect = tester.getRect(action);
        expect(rect.width, greaterThanOrEqualTo(48));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(rect.left, greaterThanOrEqualTo(bounds.left));
        expect(rect.right, lessThanOrEqualTo(bounds.right));
        expect(rect.top, greaterThanOrEqualTo(bounds.top));
        expect(rect.bottom, lessThanOrEqualTo(bounds.bottom));
        return rect;
      }).toList();
      for (var i = 0; i < hitTargets.length; i++) {
        for (var j = i + 1; j < hitTargets.length; j++) {
          expect(hitTargets[i].overlaps(hitTargets[j]), isFalse);
        }
      }

      if (!compact) {
        await tester.tap(bell);
        await tester.pumpAndSettle();
        expect(find.text('Notificaciones'), findsOneWidget);
        expect(find.text('Ver todos los anuncios y avisos'), findsOneWidget);
        await tester.tap(bell);
        await tester.pumpAndSettle();
      }

      for (var pass = 0; pass < 2; pass++) {
        if (compact) {
          await tester.tap(find.byType(DrawerButton));
          await tester.pumpAndSettle();
          final drawerSearch = find.descendant(
            of: find.byType(Drawer),
            matching: find.text('Buscar en la clínica'),
          );
          expect(drawerSearch.hitTestable(), findsOneWidget);
          await tester.tap(drawerSearch);
        } else {
          await tester.tap(search);
        }
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsOneWidget);
        final navigator = tester.state<NavigatorState>(find.byType(Navigator));
        navigator.pop();
        await tester.pumpAndSettle();
        if (pass == 0) {
          await tester.drag(find.byType(ListView).first, const Offset(0, -250));
          await tester.pumpAndSettle();
        }
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      core.dispose();
      auth.dispose();
      await repository.controller.close();
    });
  }

  testWidgets(
    '320 dp enlarged shell keeps the ray inside the glass dock and clear of content',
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
      expect(tester.getSize(title).width, greaterThan(130));
      expect(find.byTooltip('Buscar en la clínica'), findsNothing);
      final account = find.byTooltip('Mi cuenta y clínicas');
      final bell = find.byTooltip('Notificaciones, ninguna nueva');
      final bellPlate = find.byKey(const ValueKey('shell-notice-plate'));
      expect(account, findsOneWidget);
      expect(bellPlate, findsOneWidget);
      expect(tester.getSize(bellPlate), const Size(32, 32));
      expect(tester.getCenter(bellPlate), tester.getCenter(bell));
      expect(tester.getCenter(bellPlate).dy, tester.getCenter(account).dy);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).labelBehavior,
        NavigationDestinationLabelBehavior.alwaysHide,
      );
      final ray = find.byType(FloatingActionButton);
      expect(ray, findsOneWidget);
      final list = find.byType(ListView).first;
      final shell = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(shell.floatingActionButton, isNull);
      expect(shell.bottomNavigationBar, isA<GlassDock>());
      expect(shell.extendBody, isFalse);
      final dockSurface = find.descendant(
        of: find.byType(GlassDock),
        matching: find.byType(GlassSurface),
      );
      expect(dockSurface, findsOneWidget);
      final dock = tester.getRect(dockSurface);
      expect(dock.left, greaterThan(0));
      expect(dock.right, lessThan(320));
      final shortcut = tester.getRect(ray);
      expect(dock.top - shortcut.top, closeTo(12, 1));
      expect(tester.getRect(list).bottom, lessThanOrEqualTo(shortcut.top));
      expect(shortcut.bottom, lessThanOrEqualTo(dock.bottom));
      expect(shortcut.right, lessThanOrEqualTo(dock.right));
      expect(shortcut.shortestSide, greaterThanOrEqualTo(48));
      expect(ray.hitTestable(), findsOneWidget);
      expect(
        tester.getCenter(find.byType(NavigationBar)).dx,
        closeTo(shortcut.center.dx, 1),
      );
      expect(
        find.descendant(
          of: dockSurface,
          matching: find.byType(BackdropFilter),
        ),
        findsOneWidget,
      );
      expect(tester.getRect(list).bottom, lessThanOrEqualTo(dock.top));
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
