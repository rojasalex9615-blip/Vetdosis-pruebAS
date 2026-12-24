import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/widgets/radial_shortcuts.dart';
import 'package:vetdosis_pro/core/widgets/brand_progress.dart';

void main() {
  testWidgets('El arco permite arrastrar y cancelar sobre el rayo', (t) async {
    SharedPreferences.setMockInitialValues({});
    final calls = <String>[];
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 640);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: SizedBox(
            height: 64,
            child: Center(
              child: RadialShortcuts(
                scope: 'demo',
                options: const [
                  ('Uno', Icons.home),
                  ('Dos', Icons.pets),
                  ('Tres', Icons.add),
                  ('Cuatro', Icons.person),
                ],
                onSelect: calls.add,
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final origin = t.getCenter(find.byType(FloatingActionButton));
    for (final cancel in [true, false]) {
      final gesture = await t.startGesture(origin);
      await t.pump(const Duration(milliseconds: 600));
      await t.pumpAndSettle();
      expect(find.byTooltip('Tres'), findsOneWidget);
      await gesture.moveTo(t.getCenter(find.byTooltip('Tres')));
      await t.pumpAndSettle();
      expect(find.text('Tres'), findsOneWidget);
      if (cancel) {
        await gesture.moveTo(origin);
        await t.pump();
      }
      await gesture.up();
      await t.pumpAndSettle();
      expect(calls, cancel ? isEmpty : ['Tres']);
      expect(find.byTooltip('Tres'), findsNothing);
    }
  });
  testWidgets(
    'Los permisos filtran los accesos guardados y Atrás cierra el arco',
    (t) async {
      SharedPreferences.setMockInitialValues({
        'ray.v1.demo': <String>['Oculto', 'Visible'],
      });
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            bottomNavigationBar: SizedBox(
              height: 64,
              child: Center(
                child: RadialShortcuts(
                  scope: 'demo',
                  options: const [('Visible', Icons.home)],
                  onSelect: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await t.tap(find.byType(FloatingActionButton));
      await t.pumpAndSettle();
      expect(find.byTooltip('Oculto'), findsNothing);
      expect(find.byTooltip('Visible'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byTooltip('Visible'), findsNothing);
    },
  );
  testWidgets(
    'La huella solo anuncia un porcentaje conocido y respeta movimiento reducido',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Column(
              children: [
                PawProgress(value: .5),
                PawProgress(),
                BrandProgressBar(),
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final marks = t
          .widgetList<Semantics>(find.byType(Semantics))
          .where((s) => s.properties.label == 'Cargando');
      expect(
        marks.where((s) => s.properties.value != null).single.properties.value,
        '50%',
      );
    },
  );

  testWidgets('Se puede cambiar el orden y guardar por área', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: SizedBox(
            height: 64,
            child: Center(
              child: RadialShortcuts(
                scope: 'prueba',
                options: const [('Uno', Icons.home), ('Dos', Icons.pets)],
                onSelect: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.byType(FloatingActionButton));
    await t.pumpAndSettle();
    await t.tap(find.text('Personalizar'));
    await t.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await t.tap(find.text('Uno'));
      await t.pumpAndSettle();
    }
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(
      (await SharedPreferences.getInstance()).getStringList('ray.v1.prueba'),
      ['Dos', 'Uno'],
    );
    await t.tap(find.byType(FloatingActionButton));
    await t.pumpAndSettle();
    expect(
      t.getCenter(find.byTooltip('Dos')).dx,
      lessThan(t.getCenter(find.byTooltip('Uno')).dx),
    );
    await t.tap(find.byTooltip('Cerrar'));
    await t.pumpAndSettle();
  });
}
