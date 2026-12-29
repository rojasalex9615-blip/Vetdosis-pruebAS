import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/contrast.dart';
import 'package:vetdosis_pro/modules/doses/presentation/farmacologico_views.dart';

void main() {
  for (final mode in Brightness.values) {
    testWidgets('Contraste de grupos farmacológicos en $mode', (tester) async {
      for (final group in ['I', 'II', 'III']) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(brightness: mode),
            home: Scaffold(body: GrupoChip(grupo: group)),
          ),
        );
        await tester.pumpAndSettle();
        final text = tester.widget<Text>(find.text('Grupo $group'));
        final chip = tester.widget<Container>(
          find.descendant(
            of: find.byType(GrupoChip),
            matching: find.byType(Container),
          ),
        );
        final plate = chip.decoration! as BoxDecoration;
        expect(
          contrastRatio(text.style!.color!, plate.color!),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  }
}
