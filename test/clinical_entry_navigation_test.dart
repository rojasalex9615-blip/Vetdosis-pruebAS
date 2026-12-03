import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/core/domain/navigation_access.dart';

void main() {
  for (final page in const ['Urgencias y cuidados críticos', 'Anestesia y analgesia']) {
    test('$page solo aparece a roles clínicos', () {
      ClinicMembership member(ClinicRole role) => ClinicMembership(
        clinicId: 'clinica-prueba',
        clinicName: 'Clínica de prueba',
        userId: 'usuario-prueba',
        role: role,
      );
      for (final role in const [ClinicRole.admin, ClinicRole.mvz, ClinicRole.auxiliar]) {
        expect(navigationAllowed(page, member(role)), isTrue);
      }
      for (final role in const [ClinicRole.recepcion, ClinicRole.estilista, ClinicRole.revisor]) {
        expect(navigationAllowed(page, member(role)), isFalse);
      }
    });
  }
}
