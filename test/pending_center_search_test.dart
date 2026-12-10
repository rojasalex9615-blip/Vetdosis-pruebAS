import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/pending/domain/pending_entry.dart';
import 'package:vetdosis_pro/modules/pending/presentation/pending_center_screen.dart';

void main() {
  testWidgets(
    'context search filters case and patient without altering source data',
    (tester) async {
      final changes = ChangeNotifier();
      addTearDown(changes.dispose);
      var loads = 0;
      const rows = [
        PendingEntry(
          id: '1',
          source: 'RCP',
          title: 'Evento sintético',
          state: PendingState.local,
          detail: 'Local',
          patientId: 'patient-a',
          caseId: 'case-one',
          episodeId: 'episode-one',
        ),
        PendingEntry(
          id: '2',
          source: 'RCP',
          title: 'Otro evento',
          state: PendingState.local,
          detail: 'Local',
          patientId: 'patient-b',
          caseId: 'case-two',
          episodeId: 'episode-two',
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: PendingCenterScreen(
            sources: [
              PendingSource('RCP', () async {
                loads++;
                return rows;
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
      await tester.enterText(find.byType(TextField), ' CASE-TWO ');
      await tester.pumpAndSettle();
      expect(find.text('Evento sintético'), findsNothing);
      expect(find.text('Otro evento'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'patient-a');
      await tester.pumpAndSettle();
      expect(find.text('Otro evento'), findsNothing);
      expect(find.text('Evento sintético'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'no match');
      await tester.pumpAndSettle();
      expect(
        find.text('No hay pendientes en las fuentes y filtros consultados.'),
        findsOneWidget,
      );
      expect(loads, 1);
      expect(rows, hasLength(2));
      await tester.pumpWidget(const SizedBox());
    },
  );
}
