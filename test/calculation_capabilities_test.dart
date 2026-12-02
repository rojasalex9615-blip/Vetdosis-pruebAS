import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/core/domain/calculation_capabilities.dart';

void main() {
  test('El MVZ y el administrador abren todas las calculadoras', () {
    for (final role in [ClinicRole.admin, ClinicRole.mvz]) {
      final caps = CalculationCapabilities.forMember(
        ClinicMembership(
          clinicId: 'c',
          clinicName: 'Clínica',
          userId: 'u',
          role: role,
        ),
      );
      expect(caps.agent, isTrue);
      expect(caps.package, isTrue);
      expect(caps.arithmetic, isTrue);
      expect(caps.clinical, isTrue);
      expect(caps.any, isTrue);
    }
  });

  test('El revisor solo abre la calculadora de empaque', () {
    final caps = CalculationCapabilities.forMember(
      const ClinicMembership(
        clinicId: 'c',
        clinicName: 'Clínica',
        userId: 'u',
        role: ClinicRole.revisor,
      ),
    );
    expect(caps.agent, isFalse);
    expect(caps.package, isTrue);
    expect(caps.arithmetic, isTrue);
    expect(caps.clinical, isFalse);
    expect(caps.any, isTrue);
  });

  test('Los roles sin cálculo clínico no abren ninguna calculadora', () {
    for (final role in [
      ClinicRole.auxiliar,
      ClinicRole.recepcion,
      ClinicRole.estilista,
    ]) {
      final caps = CalculationCapabilities.forMember(
        ClinicMembership(
          clinicId: 'c',
          clinicName: 'Clínica',
          userId: 'u',
          role: role,
        ),
      );
      expect(caps.any, isFalse);
    }
  });
}
