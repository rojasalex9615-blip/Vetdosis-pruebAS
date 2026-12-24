import 'inventory_test.dart' as inventory;
import 'module_navigation_dashboard_test.dart' show contract, AccessRepo;
import 'package:vetdosis_pro/modules/inventory/presentation/quick_scan_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_math_tools.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_math_menu.dart';
import 'package:vetdosis_pro/modules/doses/presentation/dose_label_scanner_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/commercial_package_dose_screen.dart';
import 'support/fake_auth.dart';
import 'dose_label_scanner_test.dart' show LabelCatalog, testClinician;

void main() {
  testWidgets(
    'Inventory access for a nonclinical role offers the price scanner and preserves the source page',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final repo = FakeAuth()
        ..rows = [
          const ClinicMembership(
            clinicId: 'a',
            userId: 'user-a',
            role: ClinicRole.auxiliar,
            clinicName: 'DEMO',
          ),
        ];
      final auth = AuthViewModel(repo);
      await auth.start();
      final core = CoreViewModel(SettingsRepository(), const AppSettings())
        ..navigate('Inventario');
      await t.pumpWidget(
        VetDosisApp(
          model: core,
          auth: auth,
          inventory: inventory.Repo(),
          moduleAccess: AccessRepo(
            Future.value(contract(enabled: 'inventory')),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byType(FloatingActionButton));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Accesos de cálculo'));
      await t.pumpAndSettle();
      expect(find.text('Escáner de precios'), findsOneWidget);
      expect(find.text('Por principio activo'), findsNothing);
      expect(find.text('Escanear y revisar etiqueta'), findsNothing);
      await t.tap(find.text('Escáner de precios'));
      await t.pumpAndSettle();
      expect(find.byType(QuickScanScreen), findsOneWidget);
      expect(core.screen, 'Inventario');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      core.dispose();
      auth.dispose();
      await repo.controller.close();
    },
  );

  testWidgets(
    'floating menu opens arithmetic and commercial routes without replacing the source screen',
    (t) async {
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
      core.navigate('Inventario');
      await t.pumpWidget(VetDosisApp(model: core, auth: auth));
      await t.pumpAndSettle();
      await t.tap(find.byType(FloatingActionButton));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Accesos de cálculo'));
      await t.pumpAndSettle();
      expect(find.text('Escanear y revisar etiqueta'), findsOneWidget);
      expect(find.text('Cálculo de dosis avanzado'), findsOneWidget);
      expect(find.text('Por principio activo'), findsOneWidget);
      await t.tap(find.text('Operaciones de dosis'));
      await t.pumpAndSettle();
      expect(find.byType(DoseMathMenu), findsOneWidget);
      await t.tap(find.text('Volumen desde dosis y concentración'));
      await t.pumpAndSettle();
      expect(find.byType(DoseMathTools), findsOneWidget);
      expect(core.screen, 'Inventario');
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await t.tap(find.byType(BackButton));
      await t.pumpAndSettle();
      await t.tap(find.byType(FloatingActionButton));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Accesos de cálculo'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cálculo de dosis avanzado'));
      await t.pumpAndSettle();
      expect(find.byType(CommercialPackageDoseScreen), findsOneWidget);
      expect(find.byType(AppBar), findsOneWidget);
      expect(core.screen, 'Inventario');
      await t.pumpWidget(const SizedBox());
      core.dispose();
      auth.dispose();
      await repo.controller.close();
    },
  );
  testWidgets('scanner review transfers only confirmed values to arithmetic', (
    t,
  ) async {
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DoseLabelScannerScreen(
              member: testClinician,
              catalogRepository: LabelCatalog(),
              reader: (_) async =>
                  'PRUEBA: 20 mg/mL, 2 mg/kg. Peso del paciente: 5 kg.',
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Tomar foto de etiqueta'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tomar foto de etiqueta'));
    await t.pumpAndSettle();
    final review = find.text('Revisar datos para cálculo rápido');
    await t.ensureVisible(review);
    await t.pumpAndSettle();
    await t.tap(review);
    await t.pumpAndSettle();
    expect(find.byType(DoseMathTools), findsNothing);
    final check = find.byType(CheckboxListTile);
    await t.scrollUntilVisible(
      check,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await t.pumpAndSettle();
    await t.tap(check);
    await t.pump();
    final use = find.text('Usar datos confirmados');
    await t.ensureVisible(use);
    await t.pumpAndSettle();
    await t.tap(use);
    await t.pumpAndSettle();
    expect(find.byType(DoseMathTools), findsOneWidget);
    expect(
      t
          .widget<TextField>(find.byKey(const ValueKey('weight')))
          .controller!
          .text,
      '5',
    );
    expect(
      t.widget<TextField>(find.byKey(const ValueKey('dose'))).controller!.text,
      '2',
    );
    expect(
      t
          .widget<TextField>(find.byKey(const ValueKey('concentration')))
          .controller!
          .text,
      '20',
    );
    expect(find.text('0,5 mL'), findsNothing);
    final calculate = find.widgetWithText(FilledButton, 'Calcular');
    await t.ensureVisible(calculate);
    await t.pumpAndSettle();
    await t.tap(calculate);
    await t.pumpAndSettle();
    expect(find.text('0,5 mL'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'review role gets arithmetic and commercial access without clinical scanner or active-dose entry',
    (t) async {
      SharedPreferences.setMockInitialValues({});
      final repo = FakeAuth()
        ..rows = [
          const ClinicMembership(
            clinicId: 'a',
            userId: 'user-a',
            role: ClinicRole.revisor,
            clinicName: 'DEMO',
          ),
        ];
      final auth = AuthViewModel(repo);
      await auth.start();
      final core = CoreViewModel(SettingsRepository(), const AppSettings());
      await t.pumpWidget(VetDosisApp(model: core, auth: auth));
      await t.pumpAndSettle();
      await t.tap(find.byType(FloatingActionButton));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Accesos de cálculo'));
      await t.pumpAndSettle();
      expect(find.text('Cálculo de dosis avanzado'), findsOneWidget);
      expect(find.text('Operaciones de dosis'), findsOneWidget);
      expect(find.text('Escanear y revisar etiqueta'), findsNothing);
      expect(find.text('Por principio activo'), findsNothing);
      await t.pumpWidget(const SizedBox());
      core.dispose();
      auth.dispose();
      await repo.controller.close();
    },
  );
}
