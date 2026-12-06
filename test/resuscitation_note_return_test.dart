import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/emergency_workspace.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/resuscitation_screen.dart';

void main() {
  testWidgets('local save failure remains visible and prevents leaving', (
    tester,
  ) async {
    final status = ValueNotifier<String>('Almacenamiento preparado');
    var attempts = 0;
    await tester.binding.setSurfaceSize(const Size(800, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ResuscitationScreen(
                    localStatus: status,
                    onSaveLocal: () async {
                      attempts++;
                      status.value = 'Error de guardado local';
                      return false;
                    },
                  ),
                ),
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Synthetic note');
    await tester.ensureVisible(find.text('Guardar borrador y volver'));
    await tester.tap(find.text('Guardar borrador y volver'));
    await tester.pumpAndSettle();
    expect(attempts, 1);
    expect(find.text('Error de guardado local'), findsOneWidget);
    expect(find.text('Registro de RCP'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    status.dispose();
  });

  testWidgets('explicit return retains a typed note before any event button', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: EmergencyWorkspace(
          patientName: 'Synthetic patient',
          species: 'Canino',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registro de RCP'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'Synthetic note entered from UI',
    );
    await tester.ensureVisible(find.text('Volver con registro temporal'));
    await tester.tap(find.text('Volver con registro temporal'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pendientes: 1'), findsOneWidget);
  });
}
