import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'clinic_register_repository.dart';

String clinicRegisterReadError(Object error, ClinicRegisterKind kind) {
  if (error is AuthException ||
      error is PostgrestException &&
          [
            'PGRST301',
            'PGRST302',
            'PGRST303',
            '28000',
            '28P01',
          ].contains(error.code)) {
    return 'La sesión venció o no pudo verificarse. Vuelve a iniciar sesión.';
  }
  if (error is PostgrestException) {
    if (error.message.contains('authentication_required')) {
      return 'La sesión no pudo verificarse. Vuelve a iniciar sesión.';
    }
    if (error.message.contains('explicit_permission_required') ||
        error.message.contains('membership_required')) {
      final label = kind == ClinicRegisterKind.rpbi
          ? 'Consultar bitácora RPBI'
          : 'Consultar protocolos de la clínica';
      return 'Tu cuenta requiere el permiso «$label» (${kind.code}.read) en esta clínica.';
    }
    if (error.code == '42501') {
      return 'El servidor denegó el acceso al registro de esta clínica. Revisa los permisos del módulo.';
    }
    if (['PGRST202', '42883', '42P01', '42703'].contains(error.code)) {
      return 'El contrato del registro no está disponible o no coincide con esta versión de la app.';
    }
  }
  if (error is SocketException ||
      error is TimeoutException ||
      error is ClientException) {
    return 'No se pudo conectar con el registro. Revisa la conexión y reintenta.';
  }
  if (error is FormatException) {
    return 'La respuesta del registro no coincide con la clínica o el formato esperado.';
  }
  return 'No se pudo consultar el registro. Reintenta y conserva este mensaje si vuelve a ocurrir.';
}
