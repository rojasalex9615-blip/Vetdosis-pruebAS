import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/inventory/presentation/sale_screen.dart';

import 'inventory_test.dart' show Repo;

class _PendingRepo extends Repo {
  final calls = <Map<String, dynamic>>[];
  Map<String, dynamic>? pendingIntent;

  @override
  Future<dynamic> write(String command, Map<String, dynamic> args) async {
    if (command != 'inv_cash_pending_qa') {
      throw StateError('The fictional service must not post a sale: $command');
    }
    calls.add(Map<String, dynamic>.of(args));
    if (args.containsKey('p_operation')) {
      pendingIntent = {
        'id': 'qa-intent-1',
        'state': 'pending',
        'total': '150.25',
      };
    }
    return {
      'enabled': true,
      'service_id': 'fixture-catalog-service',
      ...?pendingIntent,
    };
  }
}

Widget _screen(_PendingRepo repo, {bool enable = true}) => MaterialApp(
  home: SaleScreen(
    repository: repo,
    shift: 'qa-shift',
    products: const [],
    prescriptions: const [],
    staff: const [],
    services: const [
      {
        'id': 'fixture-catalog-service',
        'name': 'Servicio ficticio',
        'version': 4,
        'price': '150.25',
        'active': true,
      },
    ],
    admin: true,
    pendingPaymentQa: enable,
  ),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('QA starts and resumes a pending intent without posting a sale', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _PendingRepo();
    await tester.pumpWidget(_screen(repo));
    await tester.pumpAndSettle();

    final create = find.widgetWithText(
      OutlinedButton,
      'Dejar pendiente de pago',
    );
    expect(tester.widget<OutlinedButton>(create).onPressed, isNull);
    await _tap(tester, find.byTooltip('Agregar servicio del catálogo'));
    await _tap(tester, find.byType(DropdownButtonFormField<String>));
    await _tap(tester, find.text('Usar solo en esta venta').last);
    await _tap(tester, find.text('Guardar'));
    await _tap(tester, find.byKey(const ValueKey('metodo-transferencia')));
    await _tap(tester, find.byType(CheckboxListTile));
    final regular = find.widgetWithText(FilledButton, 'Registrar venta y pago');
    expect(tester.widget<FilledButton>(regular).onPressed, isNull);
    await _tap(tester, create);
    expect(find.text('Pendiente de pago: MXN 150.25'), findsOneWidget);
    expect(repo.calls, hasLength(2));
    expect(repo.calls.last, {
      'p_shift': 'qa-shift',
      'p_service': 'fixture-catalog-service',
      'p_version': 4,
      'p_expected_total': '150.25',
      'p_operation': matches(RegExp(r'^[a-f0-9]{48}$')),
    });
    expect(tester.widget<OutlinedButton>(create).onPressed, isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_screen(repo));
    await tester.pumpAndSettle();
    expect(find.text('Pendiente de pago: MXN 150.25'), findsOneWidget);
    expect(repo.calls.last, {'p_shift': 'qa-shift'});
    expect(
      repo.calls.where((args) => args.containsKey('p_operation')),
      hasLength(1),
    );
  });

  testWidgets('Normal Caja never loads the pending intent RPC', (tester) async {
    final repo = _PendingRepo();
    await tester.pumpWidget(_screen(repo, enable: false));
    await tester.pumpAndSettle();
    expect(repo.calls, isEmpty);
    expect(find.text('Pago pendiente · solo pruebas'), findsNothing);
  });
}
