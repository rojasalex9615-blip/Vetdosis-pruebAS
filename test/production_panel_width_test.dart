import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/production/presentation/production_capture_forms.dart';
import 'package:vetdosis_pro/vet_ui/vet_icons.dart';
import 'package:vetdosis_pro/vet_ui/vet_theme.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('Production panel titles fit words and remain actionable at $width / $scale', (tester) async {
        tester.view.physicalSize = Size(width, 1100);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final titles = ['Nuevo lote', 'Registro productivo', 'Evento de manejo'];
        String? opened;
        await tester.pumpWidget(MaterialApp(home: Scaffold(body: MediaQuery(
          data: MediaQueryData(size: Size(width, 1100), textScaler: TextScaler.linear(scale)),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ProductionActions(children: [
              for (final title in titles)
                ProductionShortcut(panel: true, label: title, icon: VetIcons.clipboardList,
                  accent: VetColors.lilac, onPressed: () => opened = title),
            ]),
          ),
        ))));
        await tester.pumpAndSettle();
        for (final title in titles) {
          final label = find.byKey(ValueKey('production-panel-title-$title'));
          expect(label, findsOneWidget);
          final text = tester.widget<Text>(label);
          final ctx = tester.element(label);
          expect(text.maxLines, isNull);
          for (final word in title.split(' ')) {
            final measure = TextPainter(text: TextSpan(text: word, style: text.style),
              textDirection: TextDirection.ltr, textScaler: TextScaler.linear(scale))..layout();
            expect(tester.getSize(label).width, greaterThanOrEqualTo(measure.width),
              reason: 'a whole word must fit: $word');
            measure.dispose();
          }
        }
        final target = find.text('Registro productivo');
        await tester.ensureVisible(target);
        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(opened, 'Registro productivo');
        expect(tester.takeException(), isNull);
      });
    }
  }
}
