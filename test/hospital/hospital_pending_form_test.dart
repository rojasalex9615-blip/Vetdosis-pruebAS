import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sembast/sembast_memory.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_care.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_models.dart';
import 'package:vetdosis_pro/modules/hospital/presentation/hospital_care_form.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import '../hospital_test.dart' show stay;
import '../resuscitation_recovery_test.dart' show TestCipher;
import 'hospital_pending_test_support.dart';

Future<void> settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 10)),
  );
  await tester.pumpAndSettle();
}

Widget form(
  ControlledHospitalStore store, {
  Future<bool> Function(String operation)? save,
  bool Function()? current,
  Listenable? changes,
}) => HospitalCareForm(
  stay: stay(),
  kind: HospitalCareKind.feeding,
  reviewTypes: const [HospitalReviewType('care-type', 'Cuidados sintéticos')],
  draftStore: store,
  member: owner,
  now: () => clock,
  isCurrent: current,
  sessionChanges: changes,
  save: (_, _, _, _, op) => save?.call(op) ?? Future.value(false),
);

void main() {
  var sequence = 0;
  late Database db;
  late ControlledHospitalStore store;
  setUp(() async {
    db = await databaseFactoryMemory.openDatabase(
      'hospital-pending-form-${sequence++}',
    );
    store = ControlledHospitalStore(
      ClinicalDraftStore(db, cipher: const TestCipher()),
    );
  });
  tearDown(() => db.close());

  Future<void> prepare(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(1000, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(home: child));
    await settle(tester);
  }

  Future<void> reviewAndSave(WidgetTester tester) async {
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.ensureVisible(find.text('Guardar orden de cuidados'));
    await tester.tap(find.text('Guardar orden de cuidados'));
    await settle(tester);
  }

  testWidgets(
    'restored input requires review and identical retry keeps operation across reopening',
    (tester) async {
      await tester.runAsync(
        () => store.save('patient-a', 'stay-a', 'care-feeding', careSnapshot()),
      );
      final calls = <String>[];
      await prepare(
        tester,
        form(
          store,
          save: (op) async {
            calls.add(op);
            return false;
          },
        ),
      );
      expect(find.text('Alimento sintético'), findsOneWidget);
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        false,
      );
      await reviewAndSave(tester);
      expect(calls, ['original-operation']);
      final attempted = (await tester.runAsync(
        () => store.load('patient-a', 'stay-a', 'care-feeding'),
      ))!;
      expect(attempted['attempted'], true);
      await tester.pumpWidget(const SizedBox());
      await prepare(
        tester,
        form(
          store,
          save: (op) async {
            calls.add(op);
            return false;
          },
        ),
      );
      expect(find.textContaining('confirmación incierta'), findsOneWidget);
      expect(
        tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        false,
      );
      await reviewAndSave(tester);
      expect(calls, ['original-operation', 'original-operation']);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'confirmed order retries local cleanup without calling the server again',
    (tester) async {
      await tester.runAsync(
        () => store.save('patient-a', 'stay-a', 'care-feeding', careSnapshot()),
      );
      store.failRemove = true;
      var calls = 0;
      await prepare(
        tester,
        form(
          store,
          save: (_) async {
            calls++;
            return true;
          },
        ),
      );
      await reviewAndSave(tester);
      expect(calls, 1);
      expect(
        find.textContaining('La orden se confirmó en el servidor'),
        findsOneWidget,
      );
      expect(await tester.runAsync(store.pending), isEmpty);
      await tester.pumpWidget(const SizedBox());
      store.failRemove = false;
      await prepare(
        tester,
        form(
          store,
          save: (_) async {
            calls++;
            return true;
          },
        ),
      );
      expect(find.text('Finalizar guardado confirmado'), findsOneWidget);
      await tester.ensureVisible(find.text('Finalizar guardado confirmado'));
      await tester.tap(find.text('Finalizar guardado confirmado'));
      await settle(tester);
      expect(calls, 1);
      expect(
        await tester.runAsync(
          () => store.load('patient-a', 'stay-a', 'care-feeding'),
        ),
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'normal exit awaits encrypted last edit; failed storage keeps the form open',
    (tester) async {
      await prepare(
        tester,
        Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => form(store)),
              ),
              child: const Text('Abrir cuidados'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir cuidados'));
      await settle(tester);
      await tester.enterText(
        find.byType(TextField).first,
        'Última edición sintética',
      );
      store.failSave = true;
      await tester.pump();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir y conservar borrador'));
      await settle(tester);
      expect(find.byType(HospitalCareForm), findsOneWidget);
      expect(
        find.textContaining('No se pudo guardar el borrador cifrado'),
        findsOneWidget,
      );
      store.failSave = false;
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Salir y conservar borrador'));
      await settle(tester);
      expect(find.byType(HospitalCareForm), findsNothing);
      expect(
        (await tester.runAsync(
          () => store.load('patient-a', 'stay-a', 'care-feeding'),
        ))!['food'],
        'Última edición sintética',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'late recovery after identity change cannot reveal fields or submit',
    (tester) async {
      await tester.runAsync(
        () => store.save('patient-a', 'stay-a', 'care-feeding', careSnapshot()),
      );
      store.readGate = Completer<void>();
      var current = true;
      final changes = ChangeNotifier();
      addTearDown(changes.dispose);
      await prepare(
        tester,
        form(
          store,
          current: () => current,
          changes: changes,
          save: (_) => throw StateError('Must not submit'),
        ),
      );
      current = false;
      changes.notifyListeners();
      store.readGate!.complete();
      await settle(tester);
      expect(find.text('Alimento sintético'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('Verifica tu sesión'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
