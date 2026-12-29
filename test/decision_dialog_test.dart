import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/decision_dialog.dart';

void main() {
  for (final kind in DecisionKind.values) {
    testWidgets('Decisión $kind en teléfono con letra ampliada', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 640);
      addTearDown(t.view.reset);
      bool? result;
      await t.pumpWidget(
        MaterialApp(
          builder: (c, w) => MediaQuery(
            data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(1.4)),
            child: w!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () async {
                  result = await showDialog<bool>(
                    context: c,
                    builder: (_) => DecisionDialog(
                      title: const Text('Cambios sin guardar'),
                      content: const Text(
                        'Revisa los datos antes de continuar.',
                      ),
                      kind: kind,
                      accept: 'Salir y conservar borrador',
                    ),
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      for (final ok in [false, true]) {
        await t.tap(find.text('Abrir'));
        await t.pumpAndSettle();
        await t.tap(find.text(ok ? 'Salir y conservar borrador' : 'Cancelar'));
        await t.pumpAndSettle();
        expect(result, ok);
      }
    });
  }
}
