import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/emergency_workspace.dart';

void main() {
  for (final useBack in [true, false]) {
    testWidgets('RCP retains events after exit (back: $useBack)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(800, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final saved = <Map<String, Object>>[];
      await tester.pumpWidget(MaterialApp(home: EmergencyWorkspace(
        patientName: 'Sintético',
        species: 'Canino',
        saveEvent: (event) async => saved.add(event),
      )));
      await tester.tap(find.text('Registro de RCP'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reconocimiento del paro'));
      await tester.pump();
      if (useBack) {
        await tester.pageBack();
      } else {
        await tester.ensureVisible(find.text('Volver con registro temporal'));
        await tester.tap(find.text('Volver con registro temporal'));
      }
      await tester.pumpAndSettle();
      expect(find.textContaining('Pendientes: 1'), findsOneWidget);
      await tester.tap(find.text('Sincronizar pendientes'));
      await tester.pumpAndSettle();
      expect(saved, hasLength(1));
      expect(saved.single['kind'], 'rcp');
    });
  }
}
