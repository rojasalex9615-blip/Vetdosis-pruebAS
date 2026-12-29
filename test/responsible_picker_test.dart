import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/operations/presentation/responsible_picker.dart';

void main() {
  testWidgets(
    'Permite elegir un nombre largo y volver a todos los responsables',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 640);
      addTearDown(t.view.reset);
      String? selected;
      const name = 'Dra. Andrea Martínez de la Fuente López';
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, update) => ResponsiblePicker<String?>(
                value: selected,
                options: const {null: 'Todos los responsables', 'a': name},
                onChanged: (v) => update(() => selected = v),
              ),
            ),
          ),
        ),
      );
      for (final label in [name, 'Todos los responsables']) {
        await t.tap(find.byType(DropdownButtonFormField<String?>));
        await t.pumpAndSettle();
        expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
        await t.tap(find.text(label).last);
        await t.pumpAndSettle();
        expect(selected, label == name ? 'a' : null);
        expect(t.takeException(), isNull);
      }
    },
  );
}
