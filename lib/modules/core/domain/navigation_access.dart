import '../../auth/domain/clinic_membership.dart';
import 'module_access.dart';

/// Presentation filter only. Clinical and data authorization stays on the server.
bool navigationAllowed(
  String page,
  ClinicMembership? member, [
  ModuleAccess? access,
]) {
  if (member == null) return true;
  if (access != null && !moduleNavigationAllowed(page, member, access)) {
    return false;
  }
  final role = member.role;
  if (page == 'Urgencias y cuidados críticos' ||
      page == 'Anestesia y analgesia') {
    return [ClinicRole.admin, ClinicRole.mvz, ClinicRole.auxiliar].contains(role);
  }
  if (page == 'Control de RPBI' || page == 'Protocolos de la clínica') {
    return !member.isPersonal && role != ClinicRole.revisor;
  }
  if (role == ClinicRole.revisor) {
    // Decisión 2026-11-19: el revisor ve todo y usa las
    // herramientas — Vademécum y cálculo de dosis del empaque para comprobar
    // que la pauta da el resultado correcto — sin editar datos de la clínica.
    // La edición sigue cerrada por los permisos de cada módulo
    // (PatientAccess, canManage, canCalculate) y por la autorización del
    // servidor; este filtro solo abre la navegación.
    // La planeación financiera sigue siendo de la administración.
    if (page == 'Planeación financiera') return false;
    return true;
  }
  return switch (page) {
    'Modo revisión' => role == ClinicRole.admin,
    'Planeación financiera' => role == ClinicRole.admin,
    'Cálculos' ||
    'Cálculo rápido' ||
    'Consulta rápida de dosis' ||
    'Dosis por principio activo' ||
    'Operaciones de dosis' ||
    'Cálculos clínicos' => [ClinicRole.admin, ClinicRole.mvz].contains(role),
    'Hospitalización' || 'Receta' when access == null => [
      ClinicRole.admin,
      ClinicRole.mvz,
      ClinicRole.auxiliar,
    ].contains(role),
    'Hospitalización' || 'Receta' => true,
    'Inventario' || 'Caja' || 'Escanear producto' || 'Formatos' => true,
    'Estadísticas' ||
    'Respaldo' ||
    'Estadísticas y respaldo' when access == null => role == ClinicRole.admin,
    'Estadísticas' || 'Respaldo' || 'Estadísticas y respaldo' => true,
    'Equipo y avisos' ||
    'Anuncios y avisos' ||
    'Pendientes del equipo' ||
    'Productividad y semana' => !member.isPersonal,
    'Control de asistencia' => !member.isPersonal,
    _ => true,
  };
}
