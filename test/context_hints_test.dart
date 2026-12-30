import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/operations/presentation/productivity_screen.dart';
import 'productivity_test.dart' show ProductivityFake, member;

void main() {
  testWidgets(
    'Las pistas de rutina aparecen al enfocar y se ocultan al escribir',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 880));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          home: ProductivityScreen(
            repository: ProductivityFake(),
            member: member,
          ),
        ),
      );
      await t.pumpAndSettle();
      for (final title in ['Rutinas recurrentes', 'Agregar rutina']) {
        await t.ensureVisible(find.text(title));
        await t.pumpAndSettle();
        await t.tap(find.text(title));
        await t.pumpAndSettle();
      }
      final task = find.widgetWithText(TextField, 'Tarea');
      final area = find.widgetWithText(TextField, 'Área');
      double opacity(String hint) => t
          .widget<AnimatedOpacity>(
            find
                .ancestor(
                  of: find.text(hint),
                  matching: find.byType(AnimatedOpacity),
                )
                .first,
          )
          .opacity;
      const example = 'Ej. Revisar el inventario';
      expect(opacity(example), 0);
      await t.tap(task);
      await t.pumpAndSettle();
      expect(opacity(example), 1);
      expect(t.widget<TextField>(task).controller!.text, isEmpty);
      await t.enterText(task, 'Revisar existencias');
      await t.pumpAndSettle();
      expect(opacity(example), 0);
      await t.tap(area);
      await t.pumpAndSettle();
      expect(opacity('Ej. Recepción'), 1);
      expect(t.widget<TextField>(task).controller!.text, 'Revisar existencias');
      await t.tap(task);
      await t.pumpAndSettle();
      expect(opacity('Ej. Recepción'), 0);
    },
  );
}
