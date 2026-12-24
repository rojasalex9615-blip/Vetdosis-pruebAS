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
import 'package:vetdosis_pro/modules/anesthesia/presentation/anesthesia_screen.dart';
import 'package:vetdosis_pro/modules/calculations/presentation/fluid_therapy_panel.dart';
import 'package:vetdosis_pro/modules/patients/presentation/patients_screen.dart';
import 'package:vetdosis_pro/modules/forms/clinical/clinical_screen.dart';
import 'package:vetdosis_pro/modules/forms/clinical/clinical_models.dart';
import '../patients_visual_test.dart' show CatalogPatients;
import '../patients_test.dart' show membership, event;
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_models.dart';
import '../clinical_screen_contract_test.dart' show ContractClinical, admin, NoLegacyStaff;

const _dir = String.fromEnvironment('VISUAL_ROUND_DIR', defaultValue: 'review/visual-polish-307');

class _ClinicalPreview extends ContractClinical {
  _ClinicalPreview() {
    c.data.addAll({
      'patient_name': 'Paciente DEMO ficticio',
      'patient_species': 'Canino',
      'clinical_date': '2026-12-24',
      'reason': 'Demostración visual, sin uso clínico',
    });
    documents = [
      {'id': 'demo', 'title': 'Hoja DEMO ficticia', 'is_original': true, 'state':'signed', 'revision':1},
    ];
  }

  @override
  Future<ClinicalBundle> bundle(String caseId) async =>
      ClinicalBundle(c, [], [], [
        {
          'observed_at': '2026-12-24T10:00:00Z',
          'fc': '100',
          'fr': '20',
          'temperature': '38',
          'tllc': '2',
          'notes': 'Cifras sintéticas para revisión visual; no son referencias.',
        },
      ], [], []);
}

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
  captureTest('Referencias con seis siluetas e identidad en detalle', (tester) async {
    final key = GlobalKey();
    await _setup(tester, key, _demo(const ExoticsMenu(), 'Exóticos'));
    // Show the whole species group including Cuyo and Chinchilla.
    await _visible(tester, find.text('Constantes y referencias'));
    await _shot(tester, key, 'exoticos-especies');
    await _visible(tester, find.text('Cuyo'));
    await _shot(tester, key, 'exoticos-cuyo-chinchilla');
    await tester.tap(find.text('Cuyo'));
    await _settle(tester);
    await _shot(tester, key, 'exoticos-detalle-cuyo');
  });

  captureTest('Paciente y selección manual ASA; plan y enlaces actuales', (tester) async {
    final key = GlobalKey();
    await _setup(tester, key, AnesthesiaScreen(
      patientName: 'Paciente ficticio DEMO', species: 'Canino', weight: '12',
      openTool: (_, _, _) {},
    ));
    await _shot(tester, key, 'anestesia-evaluacion');
    final field = find.widgetWithText(TextField, 'Clasificación ASA (criterio MVZ)');
    await _visible(tester, field);
    await _shot(tester, key, 'anestesia-asa');
    await _visible(tester, find.widgetWithText(ChoiceChip, 'Plan anestésico y analgesia'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Plan anestésico y analgesia'));
    await _settle(tester);
    await _shot(tester, key, 'anestesia-plan');
  });

  captureTest('Fluidoterapia solo resultados aritméticos de fixture', (tester) async {
    final key = GlobalKey();
    await _setup(tester, key, _demo(const FluidTherapyPanel(), 'Fluidoterapia'));
    final fields = {'weight':'28.5','maintenance':'60','percent':'5','hours':'24','losses':'100','drop_factor':'20'};
    for (final entry in fields.entries) {
      final input = find.byKey(ValueKey('fluid:${entry.key}'));
      await _visible(tester, input);
      await tester.enterText(input, entry.value);
    }
    final calc = find.text('Calcular · Fluidoterapia');
    await _visible(tester, calc);
    await tester.tap(calc);
    await _settle(tester);
    await _visible(tester, find.text('Volumen del periodo (ml): 3235'));
    await _shot(tester, key, 'fluidoterapia-resultados');
  });

  captureTest('Expediente con identidad y datos ficticios', (tester) async {
    final key = GlobalKey();
    final repo = CatalogPatients();
    repo.roster[0] = const VetPatient(id:'dog', clinicId:'a', name:'Lúna DEMO',
        species:'Canino', breed:'Mestizo', sex:'hembra', birthDate:'2024-01-01', ownerId:'owner-a');
    repo.rows = [
      event(EventKind.weight, data: {'date':'2026-12-24','kg':'12'}),
      event(EventKind.allergy, data: {'date':'2026-12-24','substance':'Alérgeno ficticio DEMO','reaction':'Registro sintético','notes':'Sin uso clínico'}),
      event(EventKind.soap, data: {'date':'2026-12-23','reason':'Consulta DEMO ficticia',
          'subjective':'Texto de demostración','objective':'Sin hallazgos reales',
          'assessment':'No evaluado: fixture','plan':'No aplicado: fixture'}),
    ];
    await _setup(tester, key, _demo(PatientsScreen(repository: repo, member: membership(ClinicRole.admin)), 'Pacientes'));
    await _visible(tester, find.text('Lúna DEMO'));
    await tester.tap(find.text('Lúna DEMO'));
    await _settle(tester);
    await _visible(tester, find.text('Expediente abierto'));
    await _shot(tester, key, 'paciente-expediente');
    await _visible(tester, find.text('Historial'));
    await tester.tap(find.text('Historial'));
    await _settle(tester);
    await _visible(tester, find.text('Historial clínico'));
    await _shot(tester, key, 'paciente-historial');
  });

  captureTest('Cabecera de caso, PDF existente y constantes ficticias', (tester) async {
    final key = GlobalKey();
    await _setup(tester, key, ClinicalScreen(repository: _ClinicalPreview(), forms: NoLegacyStaff(), member: admin));
    final item = find.text('Paciente DEMO ficticio · Historia');
    await _visible(tester, item);
    await tester.tap(item);
    await _settle(tester);
    await _visible(tester, find.text('Original firmado · Hoja DEMO ficticia'));
    await _shot(tester, key, 'expediente-caso');
    await _visible(tester, find.text('Constantes estructuradas'));
    await _shot(tester, key, 'expediente-constantes');
  });
}
