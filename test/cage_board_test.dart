import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_models.dart';
import 'package:vetdosis_pro/modules/hospital/presentation/cage_board.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_isolation.dart';
import 'hospital_test.dart' show stay, task, noon;

void main() {
  for (final width in [320.0, 1080.0]) {
    testWidgets('Tablero separa estancias y tareas a $width px', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final second = HospitalStay(
        id: 'b',
        clinicId: 'a',
        patientId: 'patient-b',
        patientName: 'Otro paciente',
        species: 'Gato',
        cage: '',
        admittedAt: noon,
        version: 1,
      );
      final stays = [stay(), second];
      final tasks = [
        task(due: noon.subtract(const Duration(minutes: 30))),
        task(id: 'later', due: noon.add(const Duration(hours: 1))),
        task(
          id: 'paused',
          due: noon,
          snooze: noon.add(const Duration(minutes: 5)),
        ),
      ];
      HospitalStay? opened;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            brightness: width == 320 ? Brightness.dark : Brightness.light,
          ),
          home: Scaffold(
            body: SingleChildScrollView(
              child: CageBoard(
                stays: stays,
                snapshot: HospitalSnapshot(
                  stays,
                  tasks,
                  isolations: [
                    HospitalIsolation(
                      stayId: second.id,
                      active: true,
                      reference: 'demo',
                      steps: [],
                      reason: 'demo',
                      changedBy: 'test',
                      changedAt: noon,
                    ),
                  ],
                ),
                pending: {stays.first.id: tasks},
                now: noon,
                onOpen: (stay) => opened = stay,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Pendientes: 3'), findsOneWidget);
      expect(find.text('Pendientes: 0'), findsOneWidget);
      expect(find.text('Por atender: 1'), findsOneWidget);
      expect(find.text('Pospuestas: 1'), findsOneWidget);
      expect(find.textContaining('Próxima tarea:'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('stay-b')),
          matching: find.text('AISLAMIENTO'),
        ),
        findsOneWidget,
      );
      expect(find.text('Sin asignar'), findsOneWidget);
      final first = tester.getTopLeft(
        find.byKey(const ValueKey('stay-stay-a')),
      );
      final next = tester.getTopLeft(find.byKey(const ValueKey('stay-b')));
      if (width == 320) {
        expect(next.dy, greaterThan(first.dy));
      } else {
        expect(next.dx, greaterThan(first.dx));
      }
      await tester.tap(find.text('Otro paciente'));
      expect(opened, same(second));
      expect(tester.takeException(), isNull);
    });
  }
}
