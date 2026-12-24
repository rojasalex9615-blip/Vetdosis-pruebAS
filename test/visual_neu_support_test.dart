import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/support/domain/support_repository.dart';
import 'package:vetdosis_pro/modules/support/presentation/support_operator_screen.dart';
import 'package:vetdosis_pro/modules/support/presentation/support_screen.dart';
import 'package:vetdosis_pro/vet_ui/vet_components.dart';

const _member = ClinicMembership(
  clinicId: 'test-clinic',
  clinicName: 'Clínica ficticia',
  userId: 'test-user',
  role: ClinicRole.admin,
);

class _SupportFake implements SupportRepository {
  int created = 0;
  String? submittedCategory;

  @override
  Future<List<Map<String, dynamic>>> tickets(String clinic) async => const [];

  @override
  Future<String> create(
    String clinic,
    String category,
    String title,
    String description,
    String operation,
  ) async {
    expect(clinic, _member.clinicId);
    expect(title, 'Reporte de prueba');
    expect(description, 'Descripción ficticia del problema.');
    created++;
    submittedCategory = category;
    return 'ticket';
  }

  @override
  Future<Map<String, dynamic>> detail(String ticket) async => {
    'ticket': {'id': ticket, 'title': 'Reporte de prueba', 'body': 'Prueba'},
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
      Uri.parse('https://example.invalid/$path');
}

class _OperatorFake implements SupportOperatorRepository {
  _OperatorFake({this.enabled = true});
  final bool enabled;
  String? submittedStatus;

  @override
  Future<bool> operatorEnabled() async => enabled;

  @override
  Future<List<Map<String, dynamic>>> queue() async => [
    {'id': 'ticket', 'title': 'Ticket ficticio', 'category': 'error', 'status': 'in_progress'},
  ];

  @override
  Future<Map<String, dynamic>> operatorDetail(String ticket) async => {
    'ticket': {'id': ticket, 'title': 'Ticket ficticio', 'body': 'Descripción ficticia'},
    'messages': const [],
    'attachments': const [],
  };

  @override
  Future<void> respond(
    String ticket,
    String body,
    String status,
    String operation,
  ) async {
    expect(ticket, 'ticket');
    expect(body, 'Respuesta ficticia');
    submittedStatus = status;
  }

  @override
  Future<Uri> operatorDownload(String ticket, String path) async =>
      Uri.parse('https://example.invalid/$path');
}

void main() {
  ThemeData theme(Brightness brightness) {
    final core = CoreViewModel(
      SettingsRepository(),
      AppSettings(visualStyle: 'neu'),
    );
    addTearDown(core.dispose);
    return VetDosisApp(model: core).theme(brightness);
  }

  for (final brightness in Brightness.values) {
    testWidgets('Soporte: formulario estrecho, selector y consentimiento $brightness', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 760);
      addTearDown(tester.view.reset);
      final repo = _SupportFake();
      await tester.pumpWidget(
        MaterialApp(
          theme: theme(brightness),
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: SupportScreen(repository: repo, member: _member),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(VetSectionCard), findsNWidgets(2));
      final dropdown = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Contacto y dudas').last);
      await tester.pumpAndSettle();

      final submit = find.widgetWithText(FilledButton, 'Enviar a soporte humano');
      await tester.ensureVisible(submit);
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      expect(repo.created, 0);

      final title = find.widgetWithText(TextField, 'Título');
      final body = find.widgetWithText(
        TextField,
        'Qué pasó, qué esperabas y pasos para reproducirlo',
      );
      await tester.ensureVisible(title);
      await tester.enterText(title, 'Reporte de prueba');
      await tester.ensureVisible(body);
      await tester.enterText(body, 'Descripción ficticia del problema.');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();

      final consent = find.byType(CheckboxListTile);
      await tester.ensureVisible(consent);
      await tester.tap(consent);
      await tester.pumpAndSettle();
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(repo.created, 1);
      expect(repo.submittedCategory, 'question');
      expect(find.text('Conversación'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Operador: cola, conversación y respuesta $brightness', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 760);
      addTearDown(tester.view.reset);
      final repo = _OperatorFake();
      await tester.pumpWidget(
        MaterialApp(
          theme: theme(brightness),
          home: Scaffold(body: SupportOperatorEntry(repository: repo)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Panel de atención humana'));
      await tester.pumpAndSettle();
      expect(find.text('Cola de reportes'), findsOneWidget);
      await tester.tap(find.text('Ticket ficticio'));
      await tester.pumpAndSettle();
      expect(find.text('Conversación'), findsOneWidget);
      final response = find.widgetWithText(TextField, 'Respuesta humana');
      await tester.ensureVisible(response);
      await tester.enterText(response, 'Respuesta ficticia');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      final dropdown = find.byType(DropdownButtonFormField<String>);
      await tester.ensureVisible(dropdown);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Resuelto').last);
      await tester.pumpAndSettle();
      final submit = find.widgetWithText(FilledButton, 'Responder como soporte');
      await tester.ensureVisible(submit);
      await tester.tap(submit);
      await tester.pumpAndSettle();
      expect(repo.submittedStatus, 'resolved');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Panel humano sigue oculto si el operador no tiene permiso', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SupportOperatorEntry(repository: _OperatorFake(enabled: false)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Panel de atención humana'), findsNothing);
  });
}
