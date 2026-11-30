import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/presentation/transfusion_screen.dart';

void main() {
  testWidgets('validates product and volume before locking identity', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: TransfusionScreen(
      patientName: 'Paciente de prueba', species: 'canine',
    )));
    final capture = find.text('Prueba de compatibilidad');
    await tester.ensureVisible(capture);
    await tester.tap(capture);
    await tester.pump();
    expect(find.text('Identifica el producto y su tipo.'), findsOneWidget);
    final fields = find.byType(TextField);
    await tester.ensureVisible(fields.at(0));
    await tester.enterText(fields.at(0), 'unit-1');
    await tester.enterText(fields.at(1), 'Producto de prueba');
    await tester.ensureVisible(fields.at(3));
    await tester.enterText(fields.at(3), '-1');
    await tester.ensureVisible(capture);
    await tester.tap(capture);
    await tester.pump();
    expect(find.text('Introduce un volumen válido en mL.'), findsOneWidget);
    await tester.ensureVisible(fields.at(3));
    await tester.enterText(fields.at(3), '12,5');
    await tester.ensureVisible(capture);
    await tester.tap(capture);
    await tester.pump();
    await tester.ensureVisible(fields.at(0));
    expect(tester.widget<TextField>(fields.at(0)).readOnly, isTrue);
    expect(tester.widget<TextField>(fields.at(1)).readOnly, isTrue);
    expect(tester.widget<TextField>(fields.at(2)).readOnly, isTrue);
  });
}
