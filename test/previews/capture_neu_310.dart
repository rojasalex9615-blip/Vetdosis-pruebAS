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
import '../support/fake_auth.dart' show FakeAuth;
import '../forms_test.dart' show FakeForms;
import '../inventory_test.dart' show Repo, data;
import '../hospital_test.dart' show FakeAlarms, FakeHospital, member, stay;
import '../hospital_weight_test.dart' show WeightClinical, entry;
import 'package:vetdosis_pro/modules/hospital/presentation/hospital_weight_screen.dart';
import 'package:vetdosis_pro/modules/hospital/application/hospital_alerts.dart';
import '../patients_visual_test.dart' show CatalogPatients;
import '../remaining_test.dart' show FakeBackup, FakeAttendance;
import '../clinical_test.dart' show ClinicalFake;
import '../productivity_test.dart' as planning;
import '../clinic_register_screen_test.dart' show RegisterFake;
import '../support_welcome_test.dart' show SupportFake;
import '../ai_plans_test.dart' show AiFake;
import 'package:vetdosis_pro/modules/ai/domain/ai_repository.dart';
import 'package:vetdosis_pro/modules/attendance/domain/attendance_repository.dart';
import 'package:vetdosis_pro/modules/operations/domain/operations_repository.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'capture_home_pilot.dart' show PreviewOperations;
import 'package:vetdosis_pro/modules/production/domain/production_farm.dart';
import 'package:vetdosis_pro/modules/production/domain/production_write_repository.dart';
import 'package:vetdosis_pro/modules/production/domain/feed_write_repository.dart';
import 'package:vetdosis_pro/modules/exotics/presentation/allometric_calculator.dart';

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

class _AttendancePreview extends FakeAttendance implements AttendanceScheduleRepository {
  @override
  Future<Map<String,dynamic>> dashboard(String clinic) async => {
    'can_manage':true,'events':<Map<String,dynamic>>[],
    'week_summary':{'configured':false,'attended':0,'on_time':0,'late':0},
  };
  @override
  Future<void> saveSchedule(String clinic,String start,List<int> weekdays,int grace) async {}
}
class _OpsPreview extends PreviewOperations implements ProductivityRepository {
  _OpsPreview():super(false);
  final delegate=planning.ProductivityFake();
  @override
  Future<Map<String,dynamic>> productivity(String clinic,String week) => delegate.productivity(clinic,week);
  @override
  Future<void> planWrite(String clinic,String action,Map<String,dynamic> data,String operation) async {}
}
class _HelpPreview extends AiFake implements StarterAiRepository {
  @override
  Future<Map<String,dynamic>> starterStatus(String clinic) async => {'enabled':true,'provider':'google','model':'demo','used':0,'limit':5};
  @override
  Future<String> starterHelp(String clinic,String topic,String operation) async => 'demo-help';
  @override
  Future<String> starterChat(String clinic,String? chat,String message,String operation) async => 'demo-help';
}
class _FarmPreview implements ProductionFarmRepository {
  @override
  Future<FarmSnapshot> load(String clinicId, {required List<String> especies}) async => const FarmSnapshot();
}
class _FarmWritePreview implements ProductionWriteRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('Vista de demostración sin escritura');
}
class _FeedWritePreview implements FeedWriteRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw StateError('Vista de demostración sin escritura');
}
const _dir = String.fromEnvironment(
  'VISUAL_ROUND_DIR',
  defaultValue: 'review/visual-polish-310',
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
  if (!const {'produccion-rapidas-claro', 'produccion-catalogo-claro', 'produccion-calculadoras-claro'}.contains(name)) return;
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
  for (final dark in [false]) {
    final tone = dark ? 'oscuro' : 'claro';
    testWidgets('Ronda visual · sesion iniciada · $tone', (tester) async {
      tester.view.physicalSize = const Size(390, 1600);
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
              operations: _OpsPreview(),
              patients: CatalogPatients(),
              backup: FakeBackup(),
              attendance: _AttendancePreview(),
              clinical: ClinicalFake(),
              clinicRegisters: RegisterFake()..canWrite=false..canApprove=false..records=[{'id':'demo','recorded_at':'2026-12-24','actor_id':'DEMO','data':{'title':'Ficha documental DEMO','status':'draft','document_reference':'Ejemplo visual ficticio, sin protocolo clínico'}}],
              ai: _HelpPreview(),
              support: SupportFake(),
              farm: _FarmPreview(),
              farmWrite: _FarmWritePreview(),
              feedWrite: _FeedWritePreview(),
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
        Future<void> shot(String title, String file) async {
          final found = find.text(title);
          if (found.evaluate().isEmpty) {
            debugPrint('Omitido en fixture: $title');
            return;
          }
          final target = found.first;
          await Scrollable.ensureVisible(tester.element(target), alignment: .25);
          await _settle(tester);
          await _settle(tester);
          await _shot(tester, key, '$file-$tone');
        }
        Future<void> tap(String title) async {
          final found = find.text(title);
          if (found.evaluate().isEmpty) {
            debugPrint('Omitido en fixture: $title');
            return;
          }
          final target = found.first;
          await Scrollable.ensureVisible(tester.element(target), alignment: .25);
          await _settle(tester);
          expect(target.hitTestable(), findsOneWidget,
              reason: 'La acción $title debe estar visible antes de pulsarla');
          await tester.tap(target);
          await _settle(tester);
        }

        core.navigate('Urgencias y cuidados críticos');
        await _settle(tester);
        await shot('Consulta documental', 'urgencias-consulta');

        core.navigate('Hospitalización');
        await _settle(tester);
        await shot('Ingreso', 'hospitalizacion');

        core.navigate('Producción y grandes especies');
        await _settle(tester);
        await shot('Calculadoras rápidas', 'produccion-rapidas');
        await shot('Ovinos / caprinos', 'produccion-catalogo');
        core.navigate('Inicio');
        await _settle(tester);
        core.navigate('Producción y grandes especies');
        await _settle(tester);
        await tap('Alimento');
        await shot('Inventario de alimento', 'produccion-alimento');
        core.navigate('Inicio');
        await _settle(tester);
        core.navigate('Dashboard Pecuario');
        await _settle(tester);
        await shot('Producción Pecuaria', 'produccion-dashboard');
        await shot('Aún no hay datos de producción', 'produccion-vacio');
        await shot('Nuevo lote', 'produccion-paneles');
        await tap('Dosificación Masiva');
        if (find.text('Dosificación Masiva Pecuaria').evaluate().isNotEmpty) {
          await _shot(tester, key, 'produccion-dosificacion-$tone');
          await tap('Cerrar');
        }
        await tap('Calculadoras de Bovinos');
        await shot('Calculadora de Ración', 'produccion-calculadoras');

        core.navigate('Dashboard Exóticos');
        await _settle(tester);
        await tap('Abrir calculadora');
        if (find.byType(AllometricCalculatorCard).evaluate().isNotEmpty) {
          await _shot(tester, key, 'exoticos-panel-$tone');
        }
        await shot('Constantes y referencias', 'exoticos-especies-perla');
        await shot('Cuyo', 'exoticos-cuyo-chinchilla');
        await tap('Cuyo');
        await shot('Cuyo', 'cuyo-referencias-color');
        await tap('Volver a especies');
        await tap('Betta (Betta splendens)');
        await shot('Betta (Betta splendens)', 'exoticos-manejo');

        await tester.pumpWidget(const SizedBox());
        core.dispose();
        auth.dispose();
        await repo.controller.close();
      } finally {
        debugDisableShadows = previous;
      }
    });

  }

  testWidgets('Peso diario, labels reales y registro de muestra', (tester) async {
    tester.view.physicalSize = const Size(390, 1250);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await _fonts();
    final model = CoreViewModel(SettingsRepository(), const AppSettings(visualStyle:'neu', brightness:'light'));
    final key = GlobalKey();
    final old = debugDisableShadows;
    debugDisableShadows = false;
    try {
      final clinical = WeightClinical()
        ..actions['observe'] = true
        ..entries.add(entry());
      await tester.pumpWidget(RepaintBoundary(key:key,child: MaterialApp(
        theme: VetDosisApp(model:model).theme(Brightness.light),
        home: HospitalWeightScreen(clinical: clinical,hospital:FakeHospital(),
          member:member(ClinicRole.auxiliar), stay:stay(), onCalculate:(_,_) async {}),
      )));
      await _settle(tester);
      final row = find.textContaining('Medición:');
      expect(row, findsOneWidget);
      await tester.ensureVisible(row);
      await _shot(tester,key,'peso-diario-etiquetas-claro');
      await tester.ensureVisible(find.byType(DropdownButtonFormField<String>));
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await _settle(tester);
      await tester.tap(find.textContaining('Caso ficticio').last);
      await _settle(tester);
      await tester.tap(find.text('Registrar peso'));
      await _settle(tester);
      await _shot(tester,key,'peso-campo-claro');
      await tester.pumpWidget(const SizedBox());
    } finally {
      debugDisableShadows = old;
      model.dispose();
    }
  });
}
