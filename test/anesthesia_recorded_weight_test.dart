import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/forms/clinical/clinical_models.dart';
import 'package:vetdosis_pro/modules/patients/domain/recorded_weight.dart';

void main() {
  final now = DateTime.utc(2026, 11, 29, 12);
  Map<String, dynamic> row(String id, String observed, {
    String kg = '12.5', String unit = 'kg', String? replaces,
  }) => {
    'id': id, 'clinic_id': 'clinic', 'case_id': 'case',
    'kind': 'weight', 'unit': unit, 'value': kg,
    'observed_at': observed, 'created_at': '2026-11-29T12:00:00Z',
    'performed_by': 'mvz', 'recorded_by': 'recorder',
    if (replaces != null) 'replaces_id': replaces,
  };
  List<RecordedPatientWeight> extract(List<Map<String, dynamic>> rows, {
    String patient = 'patient', DateTime? notBefore,
  }) => recordedWeightsFromBundle(
    ClinicalBundle(ClinicalCase({
      'id': 'case', 'clinic_id': 'clinic', 'patient_id': 'patient',
      'patient_name': 'Paciente',
    }), [], rows, [], [], []),
    clinicId: 'clinic', patientId: patient, caseId: 'case',
    now: now, notBefore: notBefore,
  );

  test('corrected and future weights excluded; exact provenance retained', () {
    final weights = extract([
      row('old', '2026-11-29T09:00:00Z'),
      row('corrected', '2026-11-29T09:00:00Z', kg: '12,7', replaces: 'old'),
      row('future', '2026-11-29T13:00:00Z'),
      row('new', '2026-11-29T10:00:00Z'),
    ]);
    expect(weights.map((w) => w.id), ['new', 'corrected']);
    expect(weights.last.kg, '12.7');
    expect(weights.first.performedBy, 'mvz');
    expect(weights.first.recordedBy, 'recorder');
    expect(weights.first.caseId, 'case');
  });

  test('hospital admission cutoff remains optional and enforced', () {
    final rows = [row('old', '2026-11-28T09:00:00Z')];
    expect(extract(rows), hasLength(1));
    expect(extract(rows, notBefore: DateTime.utc(2026, 11, 29)), isEmpty);
  });

  test('wrong patient, unit or malformed weight fail closed', () {
    expect(() => extract([], patient: 'different'), throwsStateError);
    expect(() => extract([row('wrong', '2026-11-29T09:00:00Z', unit: 'lb')]),
      throwsStateError);
    expect(() => extract([row('bad', '2026-11-29T09:00:00Z', kg: '0')]),
      throwsFormatException);
  });
}
