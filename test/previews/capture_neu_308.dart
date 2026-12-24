// Private review screenshots: synthetic fixtures, never production patient data.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/exotics/presentation/exotics_menu.dart';
import 'package:vetdosis_pro/modules/patients/presentation/patients_screen.dart';
import '../patients_visual_test.dart' show CatalogPatients;
import '../patients_test.dart' show membership, event;
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_models.dart';
import 'package:vetdosis_pro/modules/welcome/presentation/guided_start_screen.dart';
import 'package:vetdosis_pro/modules/operations/presentation/appointment_calendar.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_screen.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import '../support/fake_auth.dart';

const _dir = String.fromEnvironment('VISUAL_ROUND_DIR', defaultValue: 'review/visual-polish-308');

Future<void> _fonts() async {
  await (FontLoader('Roboto')..addFont(rootBundle.load('assets/fonts/DejaVuSans.ttf'))).load();
  final jakarta = FontLoader('PlusJakartaSans');
  for (final weight in const [400, 500, 600, 700, 800]) {
    jakarta.addFont(rootBundle.load('assets/fonts/PlusJakartaSans-$weight.ttf'));
  }
  await jakarta.load();
  await (FontLoader('MaterialIcons')..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
  await (FontLoader('VetIcons')..addFont(rootBundle.load('assets/fonts/VetIcons.ttf'))).load();
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(tester.takeException(), isNull);
}

Future<void> _setup(WidgetTester tester, GlobalKey key, Widget page) async {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  await _fonts();
  final core = CoreViewModel(SettingsRepository(), const AppSettings(visualStyle: 'neu', brightness: 'light'));
  addTearDown(core.dispose);
  await tester.pumpWidget(RepaintBoundary(
    key: key,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: VetDosisApp(model: core).theme(Brightness.light),
      home: page,
    ),
  ));
  await _settle(tester);
}

Future<void> _shot(WidgetTester tester, GlobalKey key, String name) async {
  await _settle(tester);
  await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject() as RenderRepaintBoundary;
    final image = await boundary.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final file = File('$_dir/$name.png');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

Widget _demo(Widget child, String name) => Scaffold(
  appBar: AppBar(title: Text('$name · DEMO')),
  body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: child),
);

Future<void> _visible(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) {
    await tester.scrollUntilVisible(target, 250, scrollable: find.byType(Scrollable).first);
  }
  await Scrollable.ensureVisible(tester.element(target.first), alignment: .15);
  await _settle(tester);
}

void captureTest(String name, Future<void> Function(WidgetTester tester) body) {
  testWidgets(name, (tester) async {
    final old = debugDisableShadows;
    debugDisableShadows = false;
    try {
      await body(tester);
    } finally {
      debugDisableShadows = old;
    }
  });
}

void main() {
  captureTest('Guide with masked left silhouettes', (tester) async {
    final key=GlobalKey();
    await _setup(tester,key,_demo(GuidedStartScreen(scope:'demo', onNavigate: (_) {}),'Inicio guiado'));
    await _shot(tester,key,'guia-degradado');
  });
  captureTest('Exotic species and spacing', (tester) async {
    final key=GlobalKey();
    await _setup(tester,key,_demo(const ExoticsMenu(),'Exóticos'));
    await _visible(tester,find.text('Constantes y referencias'));
    await _shot(tester,key,'exoticos-especies');
    await _visible(tester,find.text('Cuyo'));
    await _shot(tester,key,'exoticos-cuyo-chinchilla');
  });
  captureTest('Calendar day selection', (tester) async {
    final key=GlobalKey();
    await _setup(tester,key,_demo(AppointmentCalendar(
      appointments:const [], selectedDay:DateTime(2026,12,24),
      today:DateTime(2026,12,23), firstDate:DateTime(2026,12,1),
      lastDate:DateTime(2027,1,31), onDateChanged:(_) {},
    ),'Agenda'));
    await _shot(tester,key,'calendario-glow');
  });
  captureTest('Patient cards neutral', (tester) async {
    final key=GlobalKey();
    final repo=CatalogPatients();
    repo.roster[0] = const VetPatient(id:'dog', clinicId:'a', name:'Lúna DEMO',
        species:'Canino', breed:'Mestizo', sex:'hembra', birthDate:'2024-01-01', ownerId:'owner-a');
    repo.rows = [event(EventKind.weight, data:{'date':'2026-12-24','kg':'12'})];
    await _setup(tester,key,_demo(PatientsScreen(repository:repo,member:membership(ClinicRole.admin)),'Pacientes'));
    await _visible(tester,find.text('Lúna DEMO'));
    await _shot(tester,key,'pacientes-neutros');
    await tester.tap(find.text('Lúna DEMO'));
    await _settle(tester);
    await _visible(tester,find.text('Expediente abierto'));
    await _shot(tester,key,'paciente-info-neutra');
  });
  captureTest('Account and the actual shell settings with dock', (tester) async {
    final key=GlobalKey();
    final repo=FakeAuth()..rows=[const ClinicMembership(clinicId:'a',userId:'user-a',role:ClinicRole.admin,clinicName:'Clínica DEMO ficticia')];
    final auth=AuthViewModel(repo);
    await auth.start();
    await _setup(tester,key,ClinicAccountScreen(model:auth));
    await _shot(tester,key,'cuenta-resumen');
    final model=CoreViewModel(SettingsRepository(),const AppSettings(visualStyle:'neu',brightness:'light'))..navigate('Ajustes');
    await tester.pumpWidget(RepaintBoundary(key:key,child:VetDosisApp(model:model,auth:auth)));
    await _settle(tester);
    await _shot(tester,key,'ajustes-dock');
    await _visible(tester,find.text('Cuenta y espacio'));
    await _shot(tester,key,'ajustes-cuenta-y-accesos');
    await tester.pumpWidget(const SizedBox());
    model.dispose();auth.dispose();await repo.controller.close();
  });
}
