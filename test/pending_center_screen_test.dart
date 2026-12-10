import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/pending/domain/pending_entry.dart';
import 'package:vetdosis_pro/modules/pending/presentation/pending_center_screen.dart';

const local = PendingEntry(
  id: 'local',
  source: 'RCP local',
  title: 'Borrador sintético',
  state: PendingState.local,
  detail: 'Aún no enviado',
  route: 'Urgencias',
);
const uncertain = PendingEntry(
  id: 'uncertain',
  source: 'RCP local',
  title: 'Confirmación sintética',
  state: PendingState.uncertain,
  detail: 'Revisar antes de continuar',
  route: 'Urgencias',
);

void main() {
  testWidgets(
    'partial source failure, state filter, and opening only navigate',
    (tester) async {
      final changes = ChangeNotifier();
      addTearDown(changes.dispose);
      final opened = <PendingEntry>[];
      await tester.pumpWidget(
        MaterialApp(
          home: PendingCenterScreen(
            sources: [
              PendingSource('RCP local', () async => [local, uncertain]),
              PendingSource('Equipo', () async => throw StateError('offline')),
            ],
            isCurrent: () => true,
            sessionChanges: changes,
            onOpen: opened.add,
            verifyAccess: () async => const Duration(hours: 1),
            clinicName: 'Clínica sintética',
            unavailableSources: const ['Hospitalización local'],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Borrador sintético'), findsOneWidget);
      expect(
        find.textContaining(
          'No se consulta en esta sesión: Hospitalización local.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('No se pudo consultar: Equipo'),
        findsOneWidget,
      );
      final chip = find.widgetWithText(
        ChoiceChip,
        PendingState.uncertain.label,
      );
      await tester.ensureVisible(chip);
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(find.text('Borrador sintético'), findsNothing);
      expect(find.text('Confirmación sintética'), findsOneWidget);
      await tester.ensureVisible(find.text('Abrir apartado'));
      await tester.tap(find.text('Abrir apartado'));
      expect(opened, [uncertain]);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'late response cannot reveal previous clinic or allow navigation',
    (tester) async {
      final changes = ChangeNotifier();
      addTearDown(changes.dispose);
      final response = Completer<List<PendingEntry>>();
      var current = true;
      await tester.pumpWidget(
        MaterialApp(
          home: PendingCenterScreen(
            sources: [PendingSource('RCP local', () => response.future)],
            isCurrent: () => current,
            sessionChanges: changes,
            onOpen: (_) => fail('Must not navigate'),
            verifyAccess: () async => const Duration(hours: 1),
            clinicName: 'Clínica sintética',
          ),
        ),
      );
      await tester.pumpAndSettle();
      current = false;
      changes.notifyListeners();
      response.complete([local]);
      await tester.pumpAndSettle();
      expect(find.text('Borrador sintético'), findsNothing);
      expect(
        find.textContaining('No se pudo verificar el acceso'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('cache expiry hides already loaded rows', (tester) async {
    final changes = ChangeNotifier();
    addTearDown(changes.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: PendingCenterScreen(
          sources: [
            PendingSource('RCP local', () async => [local]),
          ],
          isCurrent: () => true,
          sessionChanges: changes,
          onOpen: (_) => fail('Must not navigate'),
          verifyAccess: () async => const Duration(minutes: 1),
          clinicName: 'Clínica sintética',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Borrador sintético'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text('Borrador sintético'), findsNothing);
    expect(
      find.textContaining('No se pudo verificar el acceso'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('suspension clears data and resume reloads original sources', (
    tester,
  ) async {
    final changes = ChangeNotifier();
    addTearDown(changes.dispose);
    var loads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PendingCenterScreen(
          sources: [
            PendingSource('RCP local', () async {
              loads++;
              return [local];
            }),
          ],
          isCurrent: () => true,
          sessionChanges: changes,
          onOpen: (_) {},
          verifyAccess: () async => const Duration(hours: 1),
          clinicName: 'Clínica sintética',
        ),
      ),
    );
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('Borrador sintético'), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(loads, 2);
    expect(find.text('Borrador sintético'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
