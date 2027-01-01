import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_draft.dart';
import 'package:vetdosis_pro/modules/ai/domain/local_action.dart';

void main() {
  test('natural explicit registration opens draft fields', () {
    const input = 'Abre el formulario de registro de un paciente nuevo llamado Toby, canino, macho, Labrador';
    expect(PatientDraft.isCommand(input), isTrue);
    final draft = PatientDraft.parse(input);
    expect(draft.name, 'Toby');
    expect(draft.species, 'canino');
    expect(draft.sex, 'macho');
    expect(draft.breed, 'Labrador');
  });
  test('medical discharge is not registration', () {
    expect(PatientDraft.isCommand('Da de alta médica a Toby'), isFalse);
    expect(PatientDraft.isCommand('¿Cómo doy de alta a Toby?'), isFalse);
  });
  test('existing explicit catalog and calculator navigation', () {
    expect(LocalAction.parse('Busca principio activo meloxicam')?.target, LocalTarget.reference);
    expect(LocalAction.parse('Busca marca ejemplo')?.target, LocalTarget.brand);
    expect(LocalAction.parse('Abre las calculadoras')?.target, LocalTarget.calculations);
  });
}
