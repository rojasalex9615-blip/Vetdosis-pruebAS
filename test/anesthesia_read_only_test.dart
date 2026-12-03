import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/anesthesia/domain/anesthesia_record.dart';
import 'package:vetdosis_pro/modules/anesthesia/presentation/anesthesia_screen.dart';

void main() {
  testWidgets('El registro anestésico histórico no ofrece guardado ni edición', (tester) async {
    var saves = 0;
    await tester.pumpWidget(MaterialApp(
      home: AnesthesiaScreen(
        patientName: 'Paciente de prueba',
        species: 'Canino',
        readOnly: true,
        initialRecord: AnesthesiaRecord(fields: const {}, readings: const []),
        saveRecord: (_) async { saves++; },
      ),
    ));

    expect(find.text('Consulta de registro histórico.'), findsOneWidget);
    expect(find.text('Guardar en expediente'), findsNothing);
    expect(tester.widget<TextField>(find.byType(TextField).first).readOnly, isTrue);
    expect(saves, 0);
  });
}
