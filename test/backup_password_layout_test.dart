import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/backup/presentation/backup_password_dialog.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';

void main() {
  for (final mode in Brightness.values) {
    testWidgets('Backup fields with keyboard and large text in ${mode.name}', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 700);
      addTearDown(t.view.reset);
      final model = CoreViewModel(SettingsRepository(), const AppSettings());
      addTearDown(model.dispose);
      String? result;
      await t.pumpWidget(
        MaterialApp(
          theme: VetDosisApp(model: model).theme(mode),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(1.4)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  for (final create in [true, false])
                    TextButton(
                      onPressed: () async {
                        result = await requestBackupPassword(
                          context,
                          creating: create,
                        );
                      },
                      child: Text(create ? 'Crear' : 'Leer'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      Future<void> tap(Finder button) async {
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        await t.pumpAndSettle();
      }

      final fields = find.byType(TextField);
      await tap(find.text('Crear'));
      expect(fields, findsNWidgets(2));
      expect(t.widget<TextField>(fields.first).obscureText, isTrue);
      expect(t.widget<TextField>(fields.last).obscureText, isTrue);
      await t.enterText(fields.first, 'clave de prueba');
      t.view.viewInsets = const FakeViewPadding(bottom: 280);
      await t.pumpAndSettle();
      await tap(find.byTooltip('Mostrar contraseña').first);
      expect(t.widget<TextField>(fields.first).obscureText, isFalse);
      expect(t.widget<TextField>(fields.last).obscureText, isTrue);
      await tap(find.text('Proteger'));
      expect(find.text('Las contraseñas no coinciden'), findsOneWidget);
      await t.enterText(fields.last, 'clave de prueba');
      await tap(find.text('Proteger'));
      expect(result, 'clave de prueba');
      await tap(find.text('Leer'));
      expect(fields, findsOneWidget);
      expect(t.widget<TextField>(fields).obscureText, isTrue);
      await tap(find.text('Cancelar'));
      expect(result, isNull);
      expect(t.takeException(), isNull);
    });
  }
}
