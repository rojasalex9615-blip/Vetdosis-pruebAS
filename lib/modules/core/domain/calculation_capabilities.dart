import '../../auth/domain/clinic_membership.dart';

/// Qué calculadoras puede abrir cada rol. Es una puerta de presentación: el
/// servidor sigue autorizando cada dato y cada escritura.
class CalculationCapabilities {
  const CalculationCapabilities({
    required this.agent,
    required this.package,
    required this.arithmetic,
    required this.clinical,
  });

  final bool agent;
  final bool package;
  final bool arithmetic;
  final bool clinical;

  bool get any => agent || package || arithmetic || clinical;

  static const all = CalculationCapabilities(
    agent: true,
    package: true,
    arithmetic: true,
    clinical: true,
  );
  static const none = CalculationCapabilities(
    agent: false,
    package: false,
    arithmetic: false,
    clinical: false,
  );

  factory CalculationCapabilities.forMember(ClinicMembership? member) {
    if (member == null) return all;
    return switch (member.role) {
      ClinicRole.admin || ClinicRole.mvz => all,
      // El revisor comprueba la pauta del fabricante con la calculadora de
      // empaque y las operaciones aritméticas; no calcula la dosis clínica por
      // paciente ni abre el vademécum por agente como calculadora.
      ClinicRole.revisor => const CalculationCapabilities(
        agent: false,
        package: true,
        arithmetic: true,
        clinical: false,
      ),
      _ => none,
    };
  }
}
