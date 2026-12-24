// Capturas de revision visual: cuenta, clinica y actividad son sinteticas.
//
// Reproducir:
// flutter test test/previews/capture_visual_round.dart \
//   --dart-define=VISUAL_ROUND_DIR=review/visual-round-20261111
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import '../support/fake_auth.dart';
import '../forms_test.dart' show FakeForms;
import '../inventory_test.dart' show Repo, data;
import '../hospital_test.dart' show FakeAlarms, FakeHospital;
import 'package:vetdosis_pro/modules/hospital/application/hospital_alerts.dart';
import '../patients_visual_test.dart' show CatalogPatients;
import 'package:package_info_plus/package_info_plus.dart';
import 'capture_home_pilot.dart' show PreviewOperations;

class _PreviewForms extends FakeForms {
  @override
  Future<Map<String, dynamic>> branding(String clinicId) async => {};
}

/// Caja con turno abierto y cifras ficticias, para ver el resumen del dia.
class _PreviewInventory extends Repo {
  @override
  Future<dynamic> read(String command, Map<String, dynamic> args) async {
    if (command == 'inv_shift_snapshot') return super.read(command, args);
    return {
      ...data(),
      'shifts': [
        {
          'id': 'turno',
          'cashier_id': 'user-a',
          'opened_at': '2026-11-11 09:00',
          'closed_at': null,
          'opening_cash': '500.00',
        },
      ],
      'day_totals': {
        'gross': '1850.00',
        'cash': '900.00',
        'card': '650.00',
        'transfer': '300.00',
        'expense': '120.00',
        'recorded_net': '1730.00',
      },
    };
  }
}

const _dir = String.fromEnvironment(
  'VISUAL_ROUND_DIR',
  defaultValue: 'review/visual-polish-304',
);

Future<void> _fonts() async {
  await (FontLoader(
    'Roboto',
  )..addFont(rootBundle.load('assets/fonts/DejaVuSans.ttf'))).load();
  final jakarta = FontLoader('PlusJakartaSans');
  for (final weight in const [400, 500, 600, 700, 800]) {
    jakarta.addFont(
      rootBundle.load('assets/fonts/PlusJakartaSans-$weight.ttf'),
    );
  }
  await jakarta.load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  await (FontLoader(
    'VetIcons',
  )..addFont(rootBundle.load('assets/fonts/VetIcons.ttf'))).load();
}

/// Avanza el reloj un tramo fijo en vez de esperar a que todo se detenga:
/// hay pantallas con indicadores de progreso que nunca se asientan.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(tester.takeException(), isNull);
}

Future<void> _shot(WidgetTester tester, GlobalKey key, String name) async {
  await tester.runAsync(() async {
    for (final asset in const [
      'assets/brand/vetdosis-logo.png',
      'assets/brand/app-icon-transparent.png',
      // El video no corre en pruebas: la bienvenida se ve con su poster.
      'assets/brand/welcome_intro_poster.webp',
      'assets/brand/welcome_intro_dark_poster.webp',
    ]) {
      await precacheImage(AssetImage(asset), key.currentContext!);
    }
  });
  await _settle(tester);
  await tester.runAsync(() async {
    final boundary =
        key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$_dir/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  for (final dark in [false, true]) {
    final tone = dark ? 'oscuro' : 'claro';
    testWidgets('Ronda visual · sesion iniciada · $tone', (tester) async {
      tester.view.physicalSize = const Size(390, 1300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      PackageInfo.setMockInitialValues(appName: 'VetDosis Pro', packageName: 'io.github.alexcore123r.vetdosis.beta', version: '0.1.0', buildNumber: 'QA visual', buildSignature: '');
      await _fonts();
      final repo = FakeAuth()
        ..rows = [
          const ClinicMembership(
            clinicId: 'a',
            userId: 'user-a',
            role: ClinicRole.admin,
            clinicName: 'DEMO · Datos ficticios',
          ),
        ];
      final auth = AuthViewModel(repo);
      await auth.start();
      final core = CoreViewModel(
        SettingsRepository(),
        AppSettings(visualStyle: 'neu', brightness: dark ? 'dark' : 'light'),
      );
      final key = GlobalKey();
      final previous = debugDisableShadows;
      debugDisableShadows = false;
      try {
        await tester.pumpWidget(
          RepaintBoundary(
            key: key,
            child: VetDosisApp(
              model: core,
              auth: auth,
              operations: PreviewOperations(false),
              patients: CatalogPatients(),
              hospital: FakeHospital(),
              hospitalAlerts: HospitalAlerts(
                FakeAlarms(),
                await SharedPreferences.getInstance(),
              ),
              forms: _PreviewForms(),
              inventory: _PreviewInventory(),
            ),
          ),
        );
        await _settle(tester);
        for (final (page, file) in const [
          ('Pacientes', 'pacientes'),
          ('Agenda', 'agenda'),
          ('Más', 'secciones'),
          ('Ajustes', 'ajustes'),
          ('Inicio guiado', 'inicio-guiado'),
          ('Información de la app', 'informacion'),
          ('Producto y costos', 'producto'),
        ]) {
          core.navigate(page);
          await _settle(tester);
          await _shot(tester, key, '$file-$tone');
          if (page == 'Producto y costos') {
            await tester.ensureVisible(find.text('Planes de lanzamiento'));
            await _settle(tester);
            await _shot(tester, key, 'planes-$tone');
          }
          if (page == 'Inicio guiado') {
            await tester.ensureVisible(find.text('3. Conoce tus herramientas'));
            await _settle(tester);
            await _shot(tester, key, 'inicio-guiado-detalle-$tone');
          }
        }
        core.navigate('Agenda');
        await _settle(tester);
        await tester.ensureVisible(find.text('Calendario'));
        await tester.tap(find.text('Calendario'));
        await _settle(tester);
        await _shot(tester, key, 'calendario-$tone');
        core.navigate('Inicio');
        await _settle(tester);
        await tester.tap(find.byTooltip('Mi cuenta y clínicas'));
        await _settle(tester);
        await _shot(tester, key, 'perfil-$tone');
        tester.state<NavigatorState>(find.byType(Navigator).first).pop();
        await _settle(tester);
        core.navigate('Inicio');
        await _settle(tester);
        tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
        await _settle(tester);
        await _shot(tester, key, 'menu-$tone');
        await tester.pumpWidget(const SizedBox());
        core.dispose();
        auth.dispose();
        await repo.controller.close();
      } finally {
        debugDisableShadows = previous;
      }
    });

  }
}
