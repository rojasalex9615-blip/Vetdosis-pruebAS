import 'package:vetdosis_pro/modules/inventory/presentation/cash_summary.dart';
import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/doses/domain/quantity.dart';
import 'package:vetdosis_pro/modules/inventory/domain/inventory_models.dart';
import 'package:vetdosis_pro/modules/inventory/domain/inventory_repository.dart';
import 'package:vetdosis_pro/modules/inventory/presentation/inventory_view_model.dart';
import 'package:vetdosis_pro/modules/inventory/presentation/inventory_screen.dart';
import 'package:vetdosis_pro/modules/inventory/presentation/sale_screen.dart';
import 'package:vetdosis_pro/vet_ui/vet_icons.dart';

const member = ClinicMembership(
  clinicId: 'clinic',
  clinicName: 'Ficticia',
  userId: 'aux',
  role: ClinicRole.auxiliar,
);
Map<String, dynamic> data() => {
  'today': '2026-10-07',
  'timezone': 'America/Mexico_City',
  'professional': false,
  'products': [
    {
      'id': 'product',
      'nombre': 'Producto ficticio',
      'presentacion': 'Unidad ficticia',
      'stock': '3',
      'stock_minimo': '1',
      'reorder_point': '2',
      'available_stock': '2',
      'low_stock': false,
      'reorder': true,
      'm8_enabled': true,
      'm8_kind': 'producto',
      'stock_unit': 'unidad',
      'active': true,
      'precio_venta': '0.10',
      'codigo_barras': 'FICTICIO',
      'lots': [
        {
          'id': 'lot',
          'lote': 'Lote ficticio',
          'cantidad': '2',
          'caducidad': '2026-10-20',
          'days': 13,
          'expired': false,
        },
      ],
    },
  ],
  'shifts': [],
  'orders': [],
  'catalog': [],
  'staff': [],
  'prescription_items': [],
};

class Repo implements InventoryRepository {
  bool fail = false;
  Object? writeFailure;
  Completer<dynamic>? pending;
  final List<Map<String, dynamic>> writes = [];
  @override
  Future<dynamic> read(String command, Map<String, dynamic> args) async {
    if (fail) throw StateError('Denied');
    if (pending != null) return pending!.future;
    if (command == 'inv_shift_snapshot') {
      return {'shift_id': 'test', 'totals': {}, 'sales': []};
    }
    return data();
  }

  @override
  Future<dynamic> write(String command, Map<String, dynamic> args) async {
    writes.add({'command': command, ...args});
    final failure = writeFailure;
    if (failure != null) throw failure;
    return 'id';
  }

  @override
  Future<void> photo(
    String clinic,
    String product,
    int version,
    Uint8List bytes,
    String extension,
  ) async {}
  @override
  Future<String> photoUrl(String path) async => 'https://example.test';
}


Future<void> addScannedProductToSale(WidgetTester tester) async {
  await tapVisible(tester, find.text('Escanear producto para la nota de venta'));
  await tester.pumpAndSettle();
  final form = find.byType(Scaffold).last;
  await tester.tap(find.descendant(
    of: form,
    matching: find.byType(DropdownButtonFormField<String>),
  ).first);
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining('Lote ficticio').last);
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextFormField).first, '1');
  await tester.tap(find.descendant(of: form, matching: find.text('Guardar')));
  await tester.pumpAndSettle();
}

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  // A focused TextField can keep scheduling caret frames, so don't wait for
  // full settling before tapping the next control.
  await tester.pump();
  // Tras escribir en un campo, el framework desplaza la lista unos pixeles
  // para dejar el cursor a la vista, y mientras dura ese desplazamiento el
  // contenido no recibe toques. Con la pantalla de venta mas alta el campo
  // queda al borde y ese desplazamiento ya no es nulo (medido: 614 -> 610 en
  // ~200 ms). Se espera a que el destino reciba toques de verdad en vez de
  // tocar a ciegas; el toque y lo que se comprueba despues no cambian.
  for (var i = 0; i < 20 && finder.hitTestable().evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.ensureVisible(finder);
    await tester.pump();
  }
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'Caducidades separan vencidos y lotes sin fecha de las ventanas de 30 y 60 días',
    () {
      bool hit(
        int? days,
        String filter, {
        String amount = '1',
        bool blocked = false,
      }) => matchesLotFilter({
        'days': days,
        'caducidad': days == null ? null : '2026-10-01',
        'cantidad': amount,
        'expired': blocked,
      }, filter);
      expect(hit(null, 'missing'), isTrue);
      expect(hit(null, '60'), isFalse);
      expect(hit(0, '30'), isFalse);
      expect(hit(-1, '60'), isFalse);
      expect(hit(0, 'expired'), isTrue);
      expect(hit(10, '30', blocked: true), isFalse);
      expect(hit(30, '30'), isTrue);
      expect(hit(31, '30'), isFalse);
      expect(hit(31, '60'), isTrue);
      expect(hit(60, '60'), isTrue);
      expect(hit(61, '60'), isFalse);
      expect(hit(25, '30', amount: '0'), isFalse);
    },
  );
  testWidgets(
    'El saldo total no sustituye al disponible y el filtro de fármacos se puede quitar',
    (tester) async {
      final snapshot = data();
      snapshot['products'].first.remove('available_stock');
      final repo = Repo()..pending = Completer<dynamic>();
      repo.pending!.complete(snapshot);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: InventoryScreen(repository: repo, member: member),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sin dato'), findsOneWidget);
      expect(find.text('Total: 3 unidad'), findsOneWidget);
      final filter = find.text('Solo fármacos');
      await tester.ensureVisible(filter);
      await tester.tap(filter);
      await tester.pumpAndSettle();
      expect(find.textContaining('Sin coincidencias.'), findsOneWidget);
      await tester.tap(filter);
      await tester.pumpAndSettle();
      expect(find.text('Producto ficticio'), findsOneWidget);
    },
  );
  testWidgets('Inventory actions scroll horizontally and keep existing permission gates', (tester) async {
    tester.view.physicalSize = const Size(320, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = Repo();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: InventoryScreen(repository: repo, member: member)))));
    await tester.pumpAndSettle();
    final strip = find.byKey(const ValueKey('inventory-action-strip'));
    expect(tester.widget<SingleChildScrollView>(strip).scrollDirection, Axis.horizontal);
    expect(find.descendant(of: strip, matching: find.widgetWithText(ActionChip, 'Actualizar')), findsOneWidget);
    expect(repo.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('Money uses exact cents, comma input and known decimal subtotal', () {
    expect((Money.parse('0.10') + Money.parse('0,20')).decimal, '0.30');
    expect(Money.parse('0.10').times(Quantity.parse('3')).decimal, '0.30');
    expect(Money.parse('0.01').times(Quantity.parse('0.5')).decimal, '0.01');
    expect((Money.parse('1') - Money.parse('2')).decimal, '-1.00');
    expect(Money.parse('-1.01', signed: true).display, '-\$1.01 MXN');
  });
  test('Money rejects ambiguous input and fractional cent prices', () {
    for (final v in ['1.234', '1,000.00', 'NaN', '1e2', '-1']) {
      expect(() => Money.parse(v), throwsFormatException);
    }
    expect(displayMoney('1.234'), contains('revisión'));
    expect(() => stockQuantity('0'), throwsFormatException);
    expect(stockQuantity('0', zero: true), '0');
  });
  test('30/60 day alerts and expired day zero preserve missing date', () {
    expect(expiryLabel({'caducidad': 'x', 'days': 0}), contains('CADUCADO'));
    expect(expiryLabel({'caducidad': 'x', 'days': 30}), contains('30 días'));
    expect(expiryLabel({'caducidad': 'x', 'days': 60}), contains('60 días'));
    expect(expiryLabel({'caducidad': null}), contains('Sin caducidad'));
  });
  test(
    'Cut CSV freezes declared money, escapes formulas and includes reversals',
    () {
      final csv = cutCsv({
        'shift_id': 'test',
        'totals': {'gross': '0.30', 'commission': '0.10'},
        'sales': [
          {
            'id': 'sale',
            'total': '0.30',
            'lines': [
              {
                'name': '=IMPORTXML("test")',
                'quantity': '3',
                'price': '0.10',
                'total': '0.30',
              },
            ],
          },
        ],
        'reversals': [
          {'sale_id': 'old', 'reason': 'Reverso ficticio'},
        ],
      });
      expect(csv, contains("'=IMPORTXML"));
      expect(csv, contains('0.30'));
      expect(csv, contains('Reverso ficticio'));
      expect(csv.startsWith('\uFEFF'), true);
      expect(csv, contains('no comprobante fiscal'));
    },
  );
  test(
    'Privileged errors explain source, authorized total and revoked delegation',
    () {
      expect(
        inventoryError(StateError('quantified_dispensing_professional_only')),
        contains('MVZ habilitado'),
      );
      expect(
        inventoryError(StateError('dispensing_authorized_quantity_exceeded')),
        contains('ventas anteriores'),
      );
      expect(
        inventoryError(StateError('ordinary_dispensing_delegation_required')),
        contains('permiso vigente'),
      );
    },
  );
  test('Failed refresh clears private financial data', () async {
    final r = Repo();
    final m = InventoryViewModel(r, member);
    await m.load();
    await m.readCut('id');
    expect(m.cut, isNotNull);
    r.fail = true;
    await m.load();
    expect(m.dashboard, isNull);
    expect(m.cut, isNull);
    expect(m.error, isNotNull);
    m.dispose();
  });
  test('Delayed response cannot repopulate a disposed screen', () async {
    final r = Repo()..pending = Completer<dynamic>();
    final m = InventoryViewModel(r, member);
    final loading = m.load();
    m.dispose();
    r.pending!.complete(data());
    await loading;
    expect(m.dashboard, isNull);
  });
  test('Old cut cannot replace a refreshed dashboard', () async {
    final r = Repo();
    final m = InventoryViewModel(r, member);
    await m.load();
    r.pending = Completer<dynamic>();
    final waiting = m.readCut('id');
    final pending = r.pending!;
    r.pending = null;
    await m.load();
    pending.complete({'totals': {}, 'sales': []});
    await waiting;
    expect(m.cut, isNull);
    m.dispose();
  });
  testWidgets(
    'Inventory fits phone, shows dates and does not expose admin operations to auxiliary',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: InventoryScreen(repository: Repo(), member: member),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Producto ficticio'), findsOneWidget);
      expect(find.textContaining('alerta 30 días'), findsOneWidget);
      expect(find.text('Caducidad: 2026-10-20'), findsOneWidget);
      expect(find.text('2 unidad'), findsOneWidget);
      expect(find.text('Total: 3 unidad'), findsOneWidget);
      expect(find.text('Revisar resurtimiento'), findsOneWidget);
      expect(find.text('Nuevo producto'), findsNothing);
      expect(find.text('Foto con cámara'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'sin coincidencia');
      await tester.pump();
      expect(find.textContaining('Producto ficticio'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Empty cart cannot register a sale without lines or review', (
    tester,
  ) async {
    final repo = Repo();
    await tester.pumpWidget(
      MaterialApp(
        home: SaleScreen(
          repository: repo,
          shift: 'test',
          products: [],
          prescriptions: [],
          staff: [],
          admin: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Total a pagar'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CashSummary),
        matching: find.text('\$0.00 MXN'),
      ),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
    expect(repo.writes, isEmpty);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Reviewed cart submits exact quantity, lot, payment and total', (
    tester,
  ) async {
    final repo = Repo();
    await tester.pumpWidget(
      MaterialApp(
        home: SaleScreen(
          repository: repo,
          shift: 'test',
          products: (data()['products'] as List).cast<Map<String, dynamic>>(),
          prescriptions: [],
          staff: [],
          admin: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(VetIcons.cart));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lote ficticio · 2 · 2026-10-20').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, '2');
    await tester.ensureVisible(find.text('Guardar'));
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Total a pagar'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(CashSummary),
        matching: find.text('\$0.20 MXN'),
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.ensureVisible(find.text('Registrar venta y pago'));
    await tapVisible(tester, find.text('Registrar venta y pago'));
    await tester.pumpAndSettle();
    expect(repo.writes.single['p_expected_total'], '0.20');
    expect(repo.writes.single['p_method'], 'efectivo');
    final line = (repo.writes.single['p_lines'] as List).single as Map;
    expect(line['quantity'], '2');
    expect(line['lot_id'], 'lot');
    expect(line.containsKey('display'), false);
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'Reception collects two applications without selling or rededucting a bottle',
    (tester) async {
      final repo = Repo();
      await tester.pumpWidget(
        MaterialApp(
          home: SaleScreen(
            repository: repo,
            shift: 'cashier',
            products: [],
            prescriptions: [],
            staff: [],
            admin: false,
            charges: [
              {
                'id': 'application-one',
                'name': 'Aplicación 0,5 ml · receta única',
                'price': '15.00',
                'paid': false,
              },
              {
                'id': 'application-two',
                'name': 'Siguiente aplicación 0,5 ml · receta única',
                'price': '15.00',
                'paid': false,
              },
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(VetIcons.add).first);
      await tester.pump();
      await tester.tap(find.byIcon(VetIcons.add).last);
      await tester.pump();
      await tester.tap(find.byIcon(VetIcons.add).first);
      await tester.pump();
      expect(find.text('Total a pagar'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(CashSummary),
          matching: find.text('\$30.00 MXN'),
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.pump();
      await tester.ensureVisible(find.text('Registrar venta y pago'));
      await tapVisible(tester, find.text('Registrar venta y pago'));
      await tester.pumpAndSettle();
      final lines = (repo.writes.single['p_lines'] as List).cast<Map>();
      expect(lines.length, 2);
      expect(lines.map((l) => l['charge_id']).toSet(), {
        'application-one',
        'application-two',
      });
      expect(
        lines.every(
          (l) =>
              l['kind'] == 'servicio' &&
              l['quantity'] == '1' &&
              !l.containsKey('item_id') &&
              !l.containsKey('lot_id'),
        ),
        true,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Barcode cancellation leaves checkout untouched', (tester) async {
    final repo = Repo();
    await tester.pumpWidget(
      MaterialApp(
        home: SaleScreen(
          repository: repo,
          shift: 'test',
          products: (data()['products'] as List).cast<Map<String, dynamic>>(),
          prescriptions: [],
          staff: [],
          admin: false,
          scanBarcode: (_) async => null,
        ),
      ),
    );
    await tapVisible(tester, find.text('Escanear producto para la nota de venta'));
    await tester.pumpAndSettle();
    expect(repo.writes, isEmpty);
    expect(find.textContaining('No encontré un producto'), findsNothing);
  });

  testWidgets(
    'Barcode lookup trims surrounding whitespace and opens lot/quantity flow',
    (tester) async {
    final repo = Repo();
    await tester.pumpWidget(
      MaterialApp(
        home: SaleScreen(
          repository: repo,
          shift: 'test',
          products: (data()['products'] as List).cast<Map<String, dynamic>>(),
          prescriptions: [],
          staff: [],
          admin: false,
          scanBarcode: (_) async => '  FICTICIO  \n',
        ),
      ),
    );
    await tapVisible(tester, find.text('Escanear producto para la nota de venta'));
    await tester.pumpAndSettle();
    expect(find.text('Agregar Producto ficticio'), findsOneWidget);
    expect(repo.writes, isEmpty);
  });

  testWidgets('Barcode lookup reports unknown code without writing', (tester) async {
    final repo = Repo();
    await tester.pumpWidget(
      MaterialApp(
        home: SaleScreen(
          repository: repo,
          shift: 'test',
          products: (data()['products'] as List).cast<Map<String, dynamic>>(),
          prescriptions: [],
          staff: [],
          admin: false,
          scanBarcode: (_) async => 'UNKNOWN',
        ),
      ),
    );
    await tapVisible(tester, find.text('Escanear producto para la nota de venta'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No encontré un producto activo').hitTestable(),
      findsOneWidget,
    );
    expect(repo.writes, isEmpty);
  });

  testWidgets('Barcode lookup reports duplicate codes without writing', (tester) async {
    final repo = Repo();
    final products = (data()['products'] as List).cast<Map<String, dynamic>>();
    final duplicateProducts = [
      ...products,
      {...products.single, 'id': 'product-duplicate'},
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: SaleScreen(
          repository: repo,
          shift: 'test',
          products: duplicateProducts,
          prescriptions: [],
          staff: [],
          admin: false,
          scanBarcode: (_) async => 'FICTICIO',
        ),
      ),
    );
    await tapVisible(tester, find.text('Escanear producto para la nota de venta'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('asignado a más de un producto').hitTestable(),
      findsOneWidget,
    );
    expect(repo.writes, isEmpty);
  });

  testWidgets(
    'Consecutive failed barcode scans show only the latest message',
    (tester) async {
    final repo = Repo();
    final products = (data()['products'] as List).cast<Map<String, dynamic>>();
    final duplicateProducts = [
      ...products,
      {...products.single, 'id': 'product-duplicate'},
    ];
    var currentScan = 'UNKNOWN';
    await tester.pumpWidget(
      MaterialApp(
        home: SaleScreen(
          repository: repo,
          shift: 'test',
          products: duplicateProducts,
          prescriptions: [],
          staff: [],
          admin: false,
          scanBarcode: (_) async => currentScan,
        ),
      ),
    );
    final scanButton = find.text('Escanear producto para la nota de venta');
    await tester.tap(scanButton);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('No encontré un producto activo').hitTestable(),
      findsOneWidget,
    );
    currentScan = 'FICTICIO';
    await tester.tap(scanButton);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('asignado a más de un producto').hitTestable(),
      findsOneWidget,
    );
    expect(find.textContaining('No encontré un producto activo'), findsNothing);
    expect(repo.writes, isEmpty);
  });


  testWidgets('valid scan cancellation preserves an existing checkout warning', (tester) async {
    final repo = Repo()..writeFailure = StateError('Synthetic checkout failure');
    await tester.pumpWidget(
      MaterialApp(
        home: SaleScreen(
          repository: repo,
          shift: 'test',
          products: (data()['products'] as List).cast<Map<String, dynamic>>(),
          prescriptions: [],
          staff: [],
          admin: false,
          charges: [
            {
              'id': 'charge',
              'name': 'Cargo ficticio',
              'price': '1.00',
              'paid': false,
            },
          ],
          scanBarcode: (_) async => 'FICTICIO',
        ),
      ),
    );
    final chargeTile = find.ancestor(
      of: find.textContaining('Cargo ficticio'),
      matching: find.byType(ListTile),
    ).first;
    await tester.tap(find.descendant(
      of: chargeTile,
      matching: find.byIcon(VetIcons.add),
    ));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Revisé cantidades de venta, lotes, receta y total a cobrar.'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Registrar venta y pago'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se pudo completar la operación'), findsOneWidget);
    expect(repo.writes, hasLength(1));

    await tapVisible(tester, find.text('Escanear producto para la nota de venta'));
    await tester.pumpAndSettle();
    expect(find.text('Agregar Producto ficticio'), findsOneWidget);
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();

    expect(find.textContaining('No se pudo completar la operación'), findsOneWidget);
    expect(repo.writes, hasLength(1));
  });

  testWidgets('uncertain credit sale preserves operation after rejection on retry', (tester) async {
    final repo = Repo()..writeFailure = StateError('Synthetic network timeout');
    await tester.pumpWidget(
      MaterialApp(
        home: SaleScreen(
          repository: repo,
          shift: 'test',
          products: (data()['products'] as List).cast<Map<String, dynamic>>(),
          prescriptions: [],
          staff: [],
          admin: false,
          creditSupported: true,
          actor: 'mvz-test',
          scanBarcode: (_) async => 'FICTICIO',
        ),
      ),
    );
    await addScannedProductToSale(tester);
    await tester.tap(find.text('Registrar abono y dejar saldo pendiente'));
    await tester.pumpAndSettle();
    final debtorField = find.byWidgetPredicate(
      (widget) => widget is TextField &&
          widget.decoration?.labelText == 'Titular o referencia de la cuenta',
    );
    await tester.enterText(debtorField, 'Cuenta ficticia');
    await tapVisible(tester, find.text('Revisé cantidades de venta, lotes, receta y total a cobrar.'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Registrar venta con saldo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No se confirmó el registro'), findsOneWidget);
    expect(repo.writes, hasLength(1));
    final originalOperation = repo.writes.single['p_operation'];

    await tapVisible(tester, find.text('Escanear producto para la nota de venta'));
    await tester.pumpAndSettle();
    expect(find.text('Agregar Producto ficticio'), findsOneWidget);
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('No se confirmó el registro'), findsOneWidget);
    expect(repo.writes, hasLength(1));

    await tester.enterText(debtorField, 'Otra cuenta ficticia');
    await tapVisible(tester, find.text('Revisé cantidades de venta, lotes, receta y total a cobrar.'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Registrar venta con saldo'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('No cambies los datos; reintenta exactamente la misma operación'),
      findsOneWidget,
    );
    expect(repo.writes, hasLength(1));

    await tapVisible(tester, find.text('Verificar resultado de la venta'));
    await tester.pumpAndSettle();
    expect(find.text('Verifica el resultado de la venta'), findsOneWidget);
    await tester.tap(find.text('No aparece; reintentar mismos datos'));
    await tester.pumpAndSettle();
    // The original request may have committed despite its lost response. A
    // deterministic rejection on this retry must not discard the same key.
    repo.writeFailure = PostgrestException(
      message: 'insufficient_stock',
      code: 'P0001',
    );
    await tapVisible(tester, find.text('Revisé cantidades de venta, lotes, receta y total a cobrar.'));
    await tapVisible(tester, find.text('Registrar venta con saldo'));
    expect(find.textContaining('No se confirmó el registro'), findsOneWidget);
    expect(repo.writes, hasLength(2));
    expect(repo.writes[1]['p_operation'], originalOperation);
    expect(repo.writes[1]['p_debtor'], 'Cuenta ficticia');
  });


  testWidgets('uncertain credit checkout can inspect accounts without losing its operation', (tester) async {
    final repo = Repo()..writeFailure = StateError('Synthetic network timeout');
    await tester.pumpWidget(
      MaterialApp(
        home: SaleScreen(
          repository: repo,
          member: member,
          canReturn: false,
          shift: 'test',
          products: (data()['products'] as List).cast<Map<String, dynamic>>(),
          prescriptions: [],
          staff: [],
          admin: false,
          creditSupported: true,
          actor: 'mvz-test',
          scanBarcode: (_) async => 'FICTICIO',
        ),
      ),
    );
    await addScannedProductToSale(tester);
    await tester.tap(find.text('Registrar abono y dejar saldo pendiente'));
    await tester.pumpAndSettle();
    final debtorField = find.byWidgetPredicate(
      (widget) => widget is TextField &&
          widget.decoration?.labelText == 'Titular o referencia de la cuenta',
    );
    await tester.enterText(debtorField, 'Cuenta ficticia');
    await tapVisible(tester, find.text('Revisé cantidades de venta, lotes, receta y total a cobrar.'));
    await tapVisible(tester, find.text('Registrar venta con saldo'));
    final originalOperation = repo.writes.single['p_operation'];
    expect(find.textContaining('No se confirmó el registro'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Verifica el resultado de la venta'), findsOneWidget);
    await tester.tap(find.text('Seguir bloqueada'));
    await tester.pumpAndSettle();
    expect(find.text('Punto de venta'), findsOneWidget);

    await tapVisible(tester, find.text('Verificar resultado de la venta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir cuentas y abonos'));
    await tester.pumpAndSettle();
    expect(find.text('Cuentas y abonos'), findsOneWidget);
    await tester.tap(find.byType(BackButton).last);
    await tester.pumpAndSettle();

    expect(find.textContaining('sigue sin confirmarse'), findsOneWidget);
    expect(repo.writes, hasLength(1));
    await tapVisible(tester, find.text('Registrar venta con saldo'));
    expect(repo.writes, hasLength(2));
    expect(repo.writes[1]['p_operation'], originalOperation);
  });

  test('deterministic credit-sale rejections are not treated as uncertain outcomes', () {
    for (final code in const [
      'enabled_product_lot_required',
      'sale_lines_required',
    ]) {
      expect(
        isConfirmedCreditRejection(PostgrestException(
          message: code,
          code: 'P0001',
        )),
        isTrue,
        reason: '$code is a confirmed server rejection',
      );
    }
  });

  testWidgets('confirmed insufficient stock rejection does not lock credit checkout', (tester) async {
    final repo = Repo()
      ..writeFailure = PostgrestException(
        message: 'insufficient_stock',
        code: 'P0001',
      );
    await tester.pumpWidget(
      MaterialApp(
        home: SaleScreen(
          repository: repo,
          shift: 'test',
          products: (data()['products'] as List).cast<Map<String, dynamic>>(),
          prescriptions: [],
          staff: [],
          admin: false,
          creditSupported: true,
          actor: 'mvz-test',
          scanBarcode: (_) async => 'FICTICIO',
        ),
      ),
    );
    await addScannedProductToSale(tester);
    await tester.tap(find.text('Registrar abono y dejar saldo pendiente'));
    await tester.pumpAndSettle();
    final debtorField = find.byWidgetPredicate(
      (widget) => widget is TextField &&
          widget.decoration?.labelText == 'Titular o referencia de la cuenta',
    );
    await tester.enterText(debtorField, 'Cuenta ficticia');
    await tapVisible(tester, find.text('Revisé cantidades de venta, lotes, receta y total a cobrar.'));
    await tapVisible(tester, find.text('Registrar venta con saldo'));
    final rejectedOperation = repo.writes.single['p_operation'];

    expect(find.textContaining('El stock cambió o no alcanza'), findsOneWidget);
    expect(find.text('Verificar resultado de la venta'), findsNothing);
    expect(repo.writes, hasLength(1));

    await tester.enterText(debtorField, 'Cuenta corregida');
    await tapVisible(tester, find.text('Revisé cantidades de venta, lotes, receta y total a cobrar.'));
    await tapVisible(tester, find.text('Registrar venta con saldo'));

    expect(find.textContaining('El stock cambió o no alcanza'), findsOneWidget);
    expect(find.text('Verificar resultado de la venta'), findsNothing);
    expect(repo.writes, hasLength(2));
    expect(
      repo.writes[1]['p_operation'],
      isNot(rejectedOperation),
      reason: 'a confirmed rejection allows a fresh operation after correcting the payload',
    );
  });

}
