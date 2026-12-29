import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/brand_progress.dart';
import 'package:vetdosis_pro/core/widgets/workspace_panel.dart';
import 'package:vetdosis_pro/modules/forms/clinical/clinical_models.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_models.dart';
import 'package:vetdosis_pro/modules/hospital/presentation/stay_indicators.dart';
import 'hospital_test.dart' show stay, task, noon;
import 'hospital_weight_test.dart' show WeightClinical;

class ClinicalDemo extends WeightClinical {
  final readings = <Map<String, dynamic>>[];
  @override
  Future<ClinicalBundle> bundle(String caseId) async =>
      ClinicalBundle(caseData, [], [], readings, [], []);
}

Map<String, dynamic> sample(DateTime at) => {
  'case_id': 'case',
  'clinic_id': 'a',
  'observed_at': at.toUtc().toIso8601String(),
  'created_at': at.toUtc().toIso8601String(),
  'fc': '102.000000000',
  'fr': '24',
  'temperature': '38.500000000',
};

void main() {
  testWidgets(
    'Neu paw trail follows completed tasks and excludes cancellations',
    (t) async {
      Widget render(HospitalTaskState state) => MaterialApp(
        theme: ThemeData(extensions: const [WorkspaceStyle(neumorphic: true)]),
        home: Scaffold(
          body: StayIndicators(
            day: noon,
            tasks: [
              task(),
              task(id: '2', state: state),
              task(id: '3', state: HospitalTaskState.cancelled),
            ],
          ),
        ),
      );
      double? progress() =>
          t.widget<BrandProgressBar>(find.byType(BrandProgressBar)).value;
      await t.pumpWidget(render(HospitalTaskState.cancelled));
      expect(progress(), 0);
      await t.pumpWidget(render(HospitalTaskState.done));
      await t.pump(const Duration(milliseconds: 150));
      expect(progress(), allOf(greaterThan(0), lessThan(.5)));
      await t.pumpAndSettle();
      expect(progress(), .5);
      expect(find.text('1 de 2'), findsOneWidget);
    },
  );

  final now = noon.add(const Duration(hours: 2));
  Future<StayVitals?> read(ClinicalDemo repo, {bool Function()? current}) =>
      readStayVitals(
        repository: repo,
        stay: stay(),
        current: current ?? () => true,
        now: now,
      );
  test(
    'Only one in-stay set is shown, even with partial or unordered data',
    () async {
      final repo = ClinicalDemo();
      repo.readings.addAll([
        sample(noon.subtract(const Duration(minutes: 1))),
        sample(now.add(const Duration(minutes: 1))),
      ]);
      expect(await read(repo), isNull);
      repo.readings.addAll([sample(now)..remove('fr'), sample(noon)]);
      final result = await read(repo);
      expect(result!.at, now);
      expect(result.values, {'fc': '102', 'temperature': '38.5'});
    },
  );
  test(
    'Rejects missing access, other patient, wrong case or changed session',
    () async {
      final repo = ClinicalDemo()..denied = true;
      await expectLater(read(repo), throwsStateError);
      expect(repo.reads, 0);
      repo.denied = false;
      repo.readings.add(sample(noon)..['case_id'] = 'other');
      await expectLater(read(repo), throwsStateError);
      repo.readings.clear();
      repo.caseData.data['patient_id'] = 'other';
      await expectLater(read(repo), throwsStateError);
      var valid = true;
      final pending = read(ClinicalDemo(), current: () => valid);
      valid = false;
      await expectLater(pending, throwsStateError);
    },
  );
  testWidgets(
    'Accessible progress ignores cancellations; measurements load on demand',
    (t) async {
      t.view.physicalSize = const Size(320, 1600);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final repo = ClinicalDemo()..readings.add(sample(now)..remove('fr'));
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: SingleChildScrollView(
                child: StayIndicators(
                  tasks: [
                    task(),
                    task(id: '2', state: HospitalTaskState.done),
                    task(id: '3', state: HospitalTaskState.cancelled),
                  ],
                  day: noon,
                  load: () => read(repo),
                ),
              ),
            ),
          ),
        ),
      );
      expect(repo.reads, 0);
      expect(find.text('1 de 2'), findsOneWidget);
      expect(
        t
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        .5,
      );
      await t.tap(find.text('Ver signos vitales'));
      await t.pumpAndSettle();
      expect(find.text('102'), findsOneWidget);
      expect(find.text('—'), findsOneWidget);
      expect(find.text('38.5'), findsOneWidget);
      await t.tap(find.text('Ocultar signos'));
      await t.pumpAndSettle();
      expect(find.text('102'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
