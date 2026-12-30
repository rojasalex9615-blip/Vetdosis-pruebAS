import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/anesthesia/presentation/anesthesia_screen.dart';

void main() {
  testWidgets('anesthesia shows support tools for the selected section only', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(MaterialApp(home: AnesthesiaScreen(
      openTool: (_, id, _) => opened.add(id),
    )));

    expect(find.text('Referencias fisiológicas'), findsOneWidget);
    expect(find.text('Dosis y volumen'), findsNothing);
    expect(find.text('Peso metabólico'), findsNothing);
    expect(find.text('Tiempos de retiro'), findsNothing);

    await tester.ensureVisible(find.text('Plan anestésico y analgesia'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan anestésico y analgesia'));
    await tester.pumpAndSettle();
    expect(find.text('Dosis y volumen'), findsOneWidget);
    expect(find.text('Infusión continua (CRI)'), findsOneWidget);
    expect(find.text('Fluidoterapia'), findsOneWidget);
    expect(find.text('Referencias fisiológicas'), findsNothing);
    await tester.tap(find.text('Infusión continua (CRI)'));
    expect(opened, ['cri']);

    await tester.ensureVisible(find.text('Equipamiento y vía aérea'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Equipamiento y vía aérea'));
    await tester.pumpAndSettle();
    expect(find.text('Infusión continua (CRI)'), findsNothing);
  });
}
