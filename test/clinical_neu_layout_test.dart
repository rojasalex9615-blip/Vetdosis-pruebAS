import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/emergency_intake_screen.dart';
import 'package:vetdosis_pro/modules/patients/presentation/patient_form.dart';

void main() {
  for (final mode in Brightness.values) {
    testWidgets('Alta y triaje a 320 dp con texto al doble en $mode', (
      t,
    ) async {
      t.view.physicalSize = const Size(320, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final core = CoreViewModel(SettingsRepository(), const AppSettings());
      final theme = VetDosisApp(model: core).theme(mode);
      Future<void> open(Widget page) async {
        await t.pumpWidget(
          MaterialApp(
            theme: theme,
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 800),
                textScaler: TextScaler.linear(2),
              ),
              child: page,
            ),
          ),
        );
        await t.pumpAndSettle();
      }

      Future<void> reveal(String label) async {
        await t.scrollUntilVisible(
          find.text(label),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        expect(find.text(label), findsOneWidget);
        expect(t.takeException(), isNull);
      }

      await open(PatientForm(owners: const [], save: (_, _, _) async => null));
      expect(find.text('Datos del paciente'), findsOneWidget);
      await reveal('Tutor y contacto');
      await reveal('Crear paciente');
      for (final reptile in [false, true]) {
        await open(
          EmergencyIntakeScreen(
            key: ValueKey(reptile),
            patientName: 'Paciente de prueba',
            species: reptile ? 'Reptil' : 'Felino',
            reptile: reptile,
          ),
        );
        expect(
          find.text('Borrador local · sin guardar en expediente'),
          findsOneWidget,
        );
        await reveal('Prioridad manual (SET-MAT, Valderrama Falla 2023)');
        expect(find.byType(ChoiceChip), findsNWidgets(reptile ? 0 : 5));
        await reveal('Continuar con borrador');
      }
    });
  }
}
