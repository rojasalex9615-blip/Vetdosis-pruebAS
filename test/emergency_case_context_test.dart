import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/domain/emergency_case_context.dart';

void main() {
  EmergencyCaseContext context({
    String clinic = 'clinic', String patient = 'patient',
    String caseId = 'case', String user = 'user', String species = 'canine',
  }) => EmergencyCaseContext(clinicId: clinic, patientId: patient,
      caseId: caseId, userId: user, species: species);
  test('requires complete identity', () {
    expect(() => context(clinic: ' '), throwsArgumentError);
    expect(() => context(caseId: ''), throwsArgumentError);
  });
  test('invalidates context on any identity change', () {
    final original = context();
    expect(original.matches(context()), isTrue);
    for (final changed in [context(clinic: 'other'), context(patient: 'other'),
      context(caseId: 'other'), context(user: 'other'), context(species: 'feline')]) {
      expect(original.matches(changed), isFalse);
    }
  });
}
