import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Native splash uses a white composite instead of an adaptive transparent
/// background, which rendered a black rectangle on the reported device.
void main() {
  const styles = [
    'android/app/src/main/res/values-v31/styles.xml',
    'android/app/src/main/res/values-night-v31/styles.xml',
  ];

  test('El arranque de Android 12+ usa el logo compuesto sobre blanco', () {
    for (final path in styles) {
      final xml = File(path).readAsStringSync();
      expect(
        xml.contains(
          'windowSplashScreenAnimatedIcon">@drawable/vetdosis_launch_icon',
        ),
        isTrue,
        reason: '$path debe usar el icono real de la app',
      );
      for (final wrong in [
        '@drawable/vetdosis_splash',
        '@drawable/vetdosis_app_icon',
        '@mipmap/vetdosis_launcher',
      ]) {
        expect(
          xml.contains('windowSplashScreenAnimatedIcon">$wrong'),
          isFalse,
          reason: '$path no debe usar $wrong (se recorta o es el vector viejo)',
        );
      }
    }
  });

  test('El icono de arranque lleva respaldo del mismo tono que el fondo', () {
    for (final path in styles) {
      final xml = File(path).readAsStringSync();

      String valor(String atributo) {
        final match = RegExp(
          '<item name="android:$atributo">([^<]+)</item>',
        ).firstMatch(xml);
        expect(match, isNotNull, reason: '$path debe declarar $atributo');
        return match!.group(1)!.trim();
      }

      // Sin este atributo Android deja el icono en el hueco grande de 192dp y
      // compone su fondo transparente sobre negro: en el telefono aparecia un
      // cuadro negro de 191dp detras de la marca. Con el respaldo declarado el
      // hueco baja a 160dp y el cuadro desaparece, pero solo si lleva el mismo
      // tono que el fondo del arranque.
      expect(
        valor('windowSplashScreenIconBackgroundColor'),
        valor('windowSplashScreenBackground'),
        reason: '$path: el respaldo del icono debe ser el tono del arranque',
      );
    }
  });

  test(
    'El icono de inicio se compone sobre blanco sin cambiar el lanzador',
    () {
      final splash = File(
        'android/app/src/main/res/drawable/vetdosis_launch_icon.xml',
      ).readAsStringSync();
      expect(splash, contains('@android:color/white'));
      expect(splash, contains('@mipmap/vetdosis_launcher_foreground'));
      for (final directory in ['drawable', 'drawable-v21']) {
        final background = File(
          'android/app/src/main/res/$directory/launch_background.xml',
        ).readAsStringSync();
        expect(background, contains('@android:color/white'));
        expect(background, isNot(contains('<gradient')));
      }
      final adaptive = File(
        'android/app/src/main/res/mipmap-anydpi-v26/vetdosis_launcher.xml',
      );
      expect(adaptive.existsSync(), isTrue);
      expect(
        adaptive.readAsStringSync().contains('@android:color/transparent'),
        isTrue,
      );
    },
  );
}
