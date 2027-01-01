import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';

/// El quinto hueco de la barra inferior.
///
/// «Más» abria SectionMenu, el MISMO widget que el cajon lateral: la barra
/// gastaba un hueco de cinco en repetir lo que el boton de hamburguesa ya
/// daba. Ale lo noto en el APK. Ese hueco es el asistente cuando procede,
/// o Ajustes cuando no hay asistente conectado.
void main() {
  Future<CoreViewModel> abrir(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final repo = SettingsRepository();
    final core = CoreViewModel(repo, await repo.load());
    addTearDown(core.dispose);
    await tester.pumpWidget(VetDosisApp(model: core));
    await tester.pumpAndSettle();
    return core;
  }

  testWidgets('La barra no repite el cajon', (tester) async {
    final core = await abrir(tester);
    // Sin sesión el asistente no está disponible. Ajustes debe sustituir a Más,
    // sin repetir el cajón ni abrir una pantalla de asistente inaccesible.
    final destinos = tester
        .widgetList<NavigationDestination>(find.byType(NavigationDestination))
        .map((d) => d.label)
        .toList();
    expect(destinos, isNotEmpty);
    expect(
      destinos.where((l) => l == 'Ajustes'), hasLength(1),
    );
    expect(destinos, isNot(contains('Más')));
    expect(destinos, isNot(contains('Asistente')));
    await tester.tap(find.widgetWithText(NavigationDestination, 'Ajustes'));
    await tester.pumpAndSettle();
    expect(core.screen, 'Ajustes');
    expect(tester.state<ScaffoldState>(find.byType(Scaffold).first).isDrawerOpen, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Estar fuera de la barra no enciende el asistente', (
    tester,
  ) async {
    // Antes, cualquier pantalla ausente de la barra iluminaba el ULTIMO hueco,
    // que era «Más» y resultaba honesto: ahi se encontraba. Si el ultimo pasa
    // a ser el asistente, decir «estas en el asistente» mientras estas en
    // Hospitalizacion seria mentira.
    final core = await abrir(tester);
    core.navigate('Hospitalización');
    await tester.pumpAndSettle();
    final barra = tester.widgetList<NavigationBar>(find.byType(NavigationBar));
    if (barra.isEmpty) return;
    final destinos = tester
        .widgetList<NavigationDestination>(find.byType(NavigationDestination))
        .map((d) => d.label)
        .toList();
    final elegido = destinos[barra.first.selectedIndex];
    expect(
      elegido,
      isNot('Asistente'),
      reason: 'una pantalla cualquiera no puede marcar el asistente',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
