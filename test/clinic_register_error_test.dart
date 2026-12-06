import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vetdosis_pro/modules/clinic_registers/clinic_register_error.dart';
import 'package:vetdosis_pro/modules/clinic_registers/clinic_register_repository.dart';
import 'package:vetdosis_pro/modules/clinic_registers/clinic_register_screen.dart';
import 'support/fake_auth.dart';
import 'clinic_register_screen_test.dart' show RegisterFake;

class DeniedRegister extends RegisterFake {
  @override
  Future<ClinicRegisterPage> list(
    String clinic,
    ClinicRegisterKind kind,
    int offset,
  ) async => throw const PostgrestException(
    message: 'explicit_permission_required',
    code: 'P0001',
  );
}

void main() {
  test(
    'read errors distinguish grant, session, contract, connection and bad response',
    () {
      expect(
        clinicRegisterReadError(
          const PostgrestException(
            message: 'explicit_permission_required',
            code: 'P0001',
          ),
          ClinicRegisterKind.rpbi,
        ),
        contains('rpbi.read'),
      );
      expect(
        clinicRegisterReadError(
          const PostgrestException(message: 'JWT expired', code: 'PGRST301'),
          ClinicRegisterKind.protocol,
        ),
        contains('sesión'),
      );
      expect(
        clinicRegisterReadError(
          const PostgrestException(
            message: 'function missing',
            code: 'PGRST202',
          ),
          ClinicRegisterKind.protocol,
        ),
        contains('contrato'),
      );
      expect(
        clinicRegisterReadError(
          TimeoutException('test'),
          ClinicRegisterKind.rpbi,
        ),
        contains('conexión'),
      );
      expect(
        clinicRegisterReadError(
          const FormatException('test'),
          ClinicRegisterKind.rpbi,
        ),
        contains('formato'),
      );
    },
  );
  for (final denied in [true, false]) {
    testWidgets('export is disabled for denied or empty history: $denied', (
      tester,
    ) async {
      final repo = denied ? DeniedRegister() : RegisterFake();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ClinicRegisterScreen(
                repository: repo,
                member: member,
                kind: ClinicRegisterKind.rpbi,
                isCurrent: () => true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining(denied ? 'rpbi.read' : 'No hay registros'),
        findsOneWidget,
      );
      final button = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'Exportar historial CSV'),
      );
      expect(button.onPressed, isNull);
    });
  }
}
