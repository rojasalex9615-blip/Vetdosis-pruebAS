import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/welcome/presentation/public_welcome_screen.dart';
import 'package:vetdosis_pro/modules/welcome/presentation/welcome_intro_video.dart';

void main() {
  Future<void> pumpWelcome(WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: PublicWelcomeScreen(auth: null)),
    );
    await tester.pump();
  }

  testWidgets('La bienvenida se adapta al ancho sin perder los accesos', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 720);
    addTearDown(tester.view.reset);
    await pumpWelcome(tester);
    final logo = find.byType(WelcomeIntroVideo);
    final login = find.widgetWithText(FilledButton, 'Iniciar sesión');
    expect(tester.getCenter(logo).dx, lessThan(tester.getTopLeft(login).dx));
    tester.view.physicalSize = const Size(360, 800);
    await tester.pumpAndSettle();
    expect(tester.getCenter(logo).dx, closeTo(tester.getCenter(login).dx, 2));
    expect(
      tester.getBottomLeft(logo).dy,
      lessThan(tester.getTopLeft(login).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'La bienvenida abre con la animacion de marca y los dos accesos',
    (tester) async {
      await pumpWelcome(tester);
      expect(find.byType(WelcomeIntroVideo), findsOneWidget);
      expect(find.text('Bienvenido a VetDosis'), findsOneWidget);
      expect(find.text('Iniciar sesión'), findsOneWidget);
      expect(find.text('Crear cuenta'), findsOneWidget);
    },
  );

  testWidgets('Sin reproductor de video la pantalla sigue en pie', (
    tester,
  ) async {
    // En la prueba no hay plugin de video: el arranque falla y la pantalla
    // debe quedarse con el poster, sin excepciones ni hueco.
    await pumpWelcome(tester);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(WelcomeIntroVideo), findsOneWidget);
  });

  testWidgets('Las tres laminas se pueden recorrer', (tester) async {
    await pumpWelcome(tester);
    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('Qué incluye VetDosis Pro'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Cálculos con criterio'),
      200,
      scrollable: find
          .ancestor(
            of: find.text('Qué incluye VetDosis Pro'),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Cálculos con criterio'), findsOneWidget);

    await tester.tap(find.text('Siguiente'));
    await tester.pumpAndSettle();
    expect(find.text('Planes de lanzamiento'), findsOneWidget);
    expect(find.text(r'$0 MXN/mes'), findsOneWidget);
    expect(find.textContaining('250 MiB'), findsOneWidget);
    expect(find.textContaining('15 días de prueba'), findsOneWidget);
    expect(find.textContaining('primeras 50 activaciones'), findsOneWidget);
    expect(find.textContaining('La prueba y los cobros aún no están activos'), findsOneWidget);
    expect(find.text(r'$50 MXN/mes'), findsOneWidget);
    expect(
      find.text(r'Anual: $500 MXN de lanzamiento · regular $990 MXN'),
      findsOneWidget,
    );
    expect(
      find.text('Beta cerrada. Planes y precios por anunciar.'),
      findsNothing,
    );
    // Los planes ya no repiten el resumen de la lamina anterior.
    expect(find.text('IA que asiste, no decide'), findsNothing);
  });

  test('Cada tema tiene su video y su poster, y los archivos existen', () {
    for (final brightness in Brightness.values) {
      final video = WelcomeIntroVideo.assetFor(brightness);
      final poster = WelcomeIntroVideo.posterFor(brightness);
      expect(File(video).existsSync(), isTrue, reason: video);
      expect(File(poster).existsSync(), isTrue, reason: poster);
    }
    expect(
      WelcomeIntroVideo.assetFor(Brightness.dark),
      isNot(WelcomeIntroVideo.assetFor(Brightness.light)),
    );
  });
}
