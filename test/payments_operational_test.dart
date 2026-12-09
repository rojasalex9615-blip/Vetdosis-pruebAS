import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/ai/domain/ai_repository.dart';
import 'package:vetdosis_pro/modules/ai/domain/operational_tools.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/inventory/domain/inventory_repository.dart';
import 'package:vetdosis_pro/modules/inventory/presentation/payments_screen.dart';

import 'ai_plans_test.dart' show AiFake;

const member = ClinicMembership(
  clinicId: 'clinic',
  clinicName: 'Clínica sintética',
  userId: 'user-a',
  role: ClinicRole.admin,
);

const paymentJson = '''
{
  "direction": "ingreso",
  "method": "transferencia",
  "amount": "1250.50",
  "provider": "Banco sintético",
  "external_reference": "ref-synthetic",
  "occurred_at": "2026-12-05T16:30:00-06:00",
  "notes": "Referencia declarada por el usuario"
}
''';

class PaymentsFake implements InventoryRepository {
  @override
  Future<dynamic> read(String command, Map<String, dynamic> args) async => {
    'sales': <Map<String, dynamic>>[],
    'transactions': <Map<String, dynamic>>[],
  };
  @override
  Future<dynamic> write(String command, Map<String, dynamic> args) async => null;
  @override
  Future<void> photo(
    String clinic,
    String product,
    int version,
    Uint8List bytes,
    String extension,
  ) async {}
  @override
  Future<String> photoUrl(String path) async => '';
}

class OperationalAiFake extends AiFake implements OperationalAiGateway {
  final List<Map<String, dynamic>> commits = [];

  @override
  Future<Map<String, dynamic>> prepareOperationalPayment({
    required String chat,
    required String connection,
    required String model,
    required String message,
    required String operation,
    required bool personal,
    required bool team,
  }) async => throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> commitOperationalPayment({
    required String clinic,
    required String operation,
    required Map<String, dynamic> confirmation,
    required Map<String, dynamic> payload,
    required bool confirmed,
  }) async {
    commits.add({
      'clinic': clinic,
      'operation': operation,
      'confirmation': confirmation,
      'payload': payload,
      'confirmed': confirmed,
    });
    return {'status': 'committed', 'result': 'receipt-1'};
  }
}

PreparedOperationalPayment preparedPayment() {
  final draft = AiOperationalTools.parsePaymentPrefill(
    tool: 'payment.reference.prefill',
    output: paymentJson,
  ).toMap();
  return PreparedOperationalPayment.parse(
    response: {
      'draft': draft,
      'confirmation': {
        'actorId': member.userId,
        'clinicId': member.clinicId,
        'operationId': '0123456789abcdef0123456789abcdef0123456789abcdef',
        'tool': 'payment.reference.prefill',
        'fingerprint': operationalPayloadFingerprint(draft),
        'issuedAt': 1800000000000,
        'expiresAt': 1800000120000,
      },
    },
    actorId: member.userId,
    clinicId: member.clinicId,
    operationId: '0123456789abcdef0123456789abcdef0123456789abcdef',
  );
}

Future<void> openPreparedReport(WidgetTester tester) async {
  await tester.tap(find.text('Preparar referencia con IA'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).last, 'Cobro de prueba');
  await tester.tap(find.text('Continuar'));
  await tester.pumpAndSettle();
  final submit = find.text('Revisar y registrar referencia');
  await tester.scrollUntilVisible(
    submit,
    200,
    scrollable: find.byType(Scrollable).last,
  );
  expect(submit, findsOneWidget);
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'AI prepare commits the bound draft through the server cycle',
    (tester) async {
      final gateway = OperationalAiFake();
      final prepared = preparedPayment();
      await tester.pumpWidget(
        MaterialApp(
          home: PaymentsScreen(
            repository: PaymentsFake(),
            member: member,
            ai: gateway,
            operationalDraft:
                (
                  BuildContext context, {
                  required AiRepository repository,
                  required ClinicMembership member,
                  required String title,
                  required String request,
                }) async => prepared,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await openPreparedReport(tester);
      expect(find.text('Confirmar y registrar'), findsOneWidget);
      await tester.tap(find.text('Confirmar y registrar'));
      await tester.pumpAndSettle();

      expect(gateway.commits, hasLength(1));
      expect(gateway.commits.single['clinic'], 'clinic');
      expect(gateway.commits.single['operation'], '0123456789abcdef0123456789abcdef0123456789abcdef');
      expect(gateway.commits.single['confirmed'], isTrue);
      expect(
        (gateway.commits.single['payload'] as Map)['amount'],
        '1250.50',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Cancelling the review never reaches the operational gateway',
    (tester) async {
      final gateway = OperationalAiFake();
      await tester.pumpWidget(
        MaterialApp(
          home: PaymentsScreen(
            repository: PaymentsFake(),
            member: member,
            ai: gateway,
            operationalDraft:
                (
                  BuildContext context, {
                  required AiRepository repository,
                  required ClinicMembership member,
                  required String title,
                  required String request,
                }) async => preparedPayment(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await openPreparedReport(tester);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();

      expect(gateway.commits, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
