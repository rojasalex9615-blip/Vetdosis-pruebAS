import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/interface_motion.dart';
import 'package:vetdosis_pro/modules/auth/domain/personal_profile.dart';
import 'package:vetdosis_pro/modules/auth/domain/personal_profile_repository.dart';
import 'package:vetdosis_pro/modules/auth/presentation/profile_screen.dart';

class _ProfileStore implements PersonalProfileRepository {
  final response = Completer<PersonalProfile>();
  @override
  Future<PersonalProfile> save(PersonalProfile profile) => response.future;
  @override
  Future<PersonalProfile?> read(String userId) async => null;
  @override
  Future<List<PersonalProfile>> teamProfiles(String clinicId) async => [];
}

void main() {
  for (final success in [true, false]) {
    testWidgets(
      'El perfil espera la respuesta para confirmar (éxito: $success)',
      (t) async {
        final store = _ProfileStore();
        const profile = PersonalProfile(userId: 'demo');
        await t.pumpWidget(
          MaterialApp(
            home: PersonalProfileScreen(
              userId: 'demo',
              initial: profile,
              repository: store,
            ),
          ),
        );
        final save = find.text('Guardar perfil');
        await t.ensureVisible(save);
        await t.pumpAndSettle();
        await t.tap(save);
        await t.pump();
        expect(find.byType(SaveConfirmation), findsNothing);
        if (success) {
          store.response.complete(profile);
        } else {
          store.response.completeError(StateError('sin conexión'));
        }
        await t.pumpAndSettle();
        if (success) {
          expect(find.text('Perfil guardado.'), findsOneWidget);
          await t.enterText(find.byType(TextFormField).last, 'cambio');
          await t.pump();
        } else {
          expect(find.textContaining('No se pudo guardar'), findsOneWidget);
        }
        expect(find.byType(SaveConfirmation), findsNothing);
      },
    );
  }
  testWidgets('El indicador se desliza sin mover destinos', (t) async {
    Widget view(int index) => MaterialApp(
      home: Scaffold(
        bottomNavigationBar: DockSelection(
          bar: NavigationBar(
            selectedIndex: index,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home), label: 'Inicio'),
              NavigationDestination(icon: Icon(Icons.pets), label: 'Pacientes'),
            ],
          ),
        ),
      ),
    );
    await t.pumpWidget(view(0));
    await t.pumpAndSettle();
    final line = find.descendant(
      of: find.byType(AnimatedAlign),
      matching: find.byType(FractionallySizedBox),
    );
    final start = t.getCenter(line).dx;
    await t.pumpWidget(view(1));
    await t.pump(const Duration(milliseconds: 120));
    final mid = t.getCenter(line).dx;
    await t.pumpAndSettle();
    expect(mid, greaterThan(start));
    expect(mid, lessThan(t.getCenter(line).dx));
  });

  testWidgets('Inicio y Más conservan margen sin reducir el área táctil', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final width in [294.0, 334.0, 640.0]) {
      t.view.physicalSize = Size(width, 720);
      for (final selected in [0, 4]) {
        await t.pumpWidget(
          MaterialApp(
            home: Scaffold(
              bottomNavigationBar: DockSelection(
                bar: NavigationBar(
                  selectedIndex: selected,
                  height: 60,
                  labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
                  destinations: [
                    for (int i = 0; i < 5; i++)
                      NavigationDestination(
                        icon: const Icon(Icons.pets),
                        label: 'Destino $i',
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final bar = t.getRect(find.byType(NavigationBar));
        expect(bar.left, greaterThanOrEqualTo(10));
        expect(width - bar.right, greaterThanOrEqualTo(10));
        expect(bar.width / 5, greaterThanOrEqualTo(48));
        final indicator = t.getRect(
          find.byType(NavigationIndicator).at(selected),
        );
        expect(indicator.left, greaterThan(4));
        expect(width - indicator.right, greaterThan(4));
        expect(t.takeException(), isNull);
      }
    }
  });
}
