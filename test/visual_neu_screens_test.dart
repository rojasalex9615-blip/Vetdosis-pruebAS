import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/calculator_surface.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/doses/presentation/commercial_package_dose_screen.dart';
import 'package:vetdosis_pro/modules/support/domain/support_repository.dart';
import 'package:vetdosis_pro/modules/support/presentation/support_operator_screen.dart';
import 'package:vetdosis_pro/modules/support/presentation/support_screen.dart';
import 'package:vetdosis_pro/vet_ui/vet_components.dart';

const _member = ClinicMembership(
  clinicId: 'clinic',
  clinicName: 'Clínica',
  userId: 'user-a',
  role: ClinicRole.admin,
);

class _SupportFake implements SupportRepository {
  @override
  Future<List<Map<String, dynamic>>> tickets(String clinic) async => const [];
  @override
  Future<String> create(
    String clinic,
    String category,
    String title,
    String description,
    String operation,
  ) async => 'ticket';
  @override
  Future<Map<String, dynamic>> detail(String ticket) async => {
    'ticket': {'id': ticket},
    'messages': const [],
    'attachments': const [],
  };
  @override
  Future<void> message(String ticket, String body, String operation) async {}
  @override
  Future<void> attach(
    String ticket,
    String name,
    String mime,
    Uint8List bytes,
  ) async {}
  @override
  Future<Uri> download(String ticket, String path) async =>
      Uri.parse('https://example.test/$path');
}

class _OperatorFake implements SupportOperatorRepository {
  @override
  Future<bool> operatorEnabled() async => true;
  @override
  Future<List<Map<String, dynamic>>> queue() async => const [];
  @override
  Future<Map<String, dynamic>> operatorDetail(String ticket) async => {
    'ticket': {'id': ticket, 'title': '', 'body': ''},
    'messages': const [],
    'attachments': const [],
  };
  @override
  Future<void> respond(
    String ticket,
    String body,
    String status,
    String operation,
  ) async {}
  @override
  Future<Uri> operatorDownload(String ticket, String path) async =>
      Uri.parse('https://example.test/$path');
}

void main() {
  testWidgets('el formulario de soporte usa tarjetas Neu', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: SupportScreen(repository: _SupportFake(), member: _member),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(VetSectionCard), findsWidgets);
    expect(find.text('Nuevo reporte'), findsOneWidget);
    expect(find.text('Mis reportes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('el panel de atención humana usa tarjetas Neu', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: SupportOperatorScreen(repository: _OperatorFake())),
    );
    await tester.pumpAndSettle();
    expect(find.byType(VetSectionCard), findsWidgets);
    expect(find.text('Cola de reportes'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la calculadora de empaque usa la superficie Neu', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(home: CommercialPackageDoseScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CalculatorSurface), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
