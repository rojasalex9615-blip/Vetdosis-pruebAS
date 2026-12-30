import '../../../vet_ui/clinical_panel.dart';
import 'cash_summary.dart';
import '../../../core/widgets/action_pastels.dart';
import '../../../core/widgets/neu_pos.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_theme.dart';
import 'dart:convert';
import '../../auth/domain/clinic_membership.dart';
import '../../core/domain/plan_errors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../doses/domain/quantity.dart';
import '../../prescribing/presentation/rx_entry_screen.dart';
import '../../patients/presentation/patient_view_model.dart'
    show newOperationId;
import '../domain/inventory_models.dart';
import '../domain/inventory_repository.dart';
import 'barcode_screen.dart';
import 'credit_accounts_screen.dart';
import '../../../vet_ui/vet_icons.dart';

String inventoryError(Object error) {
  final planMessage = planActionError(error);
  if (planMessage != null) return planMessage;
  if (error is PostgrestException &&
      (error.code == 'PGRST202' || error.code == '42883')) {
    return 'Falta una función de base de datos para esta versión. Comprueba las migraciones SQL.';
  }
  if (error is ArgumentError) {
    return 'La app aún no permite esta operación. Actualiza a la beta más reciente.';
  }
  final text = error.toString();
  const messages = {
    'explicit_permission_required':
        'Falta un permiso vigente para esta acción. Actualiza o consulta con la administración.',
    'inventory_read_permission_required':
        'Tu acceso de consulta a inventario no está vigente.',
    'cash_collection_permission_required':
        'Cobrar requiere un permiso vigente de caja.',
    'verified_dispensing_permission_required':
        'Dispensar requiere MVZ habilitado y permiso vigente; cobrar una entrega ya registrada es un acto separado.',
    'dispensing_limit_reauthorization_required':
        'El MVZ responsable debe revisar y autorizar nuevamente la cantidad; el límite histórico no concede autoridad.',
    'dispensing_limit_authority_changed':
        'La autorización de cantidad perdió vigencia. Actualiza y solicita revisión del MVZ responsable.',
    'legacy_delivery_delegation_disabled':
        'Las delegaciones antiguas no habilitan dispensación. Se requiere habilitación profesional y permiso por persona.',
    'controlled_or_unverified_stock_adjustment_denied':
        'Este producto controlado o sin clasificación verificada no admite ajustes libres.',
    'dispensing_quantity_authorization_required':
        'El MVZ responsable debe autorizar la cantidad total de stock a dispensar para esta receta.',
    'dispensing_authorized_quantity_exceeded':
        'La cantidad supera el total autorizado para esta receta, incluyendo ventas anteriores.',
    'application_already_paid':
        'Esta aplicación ya tiene un cobro activo. Actualiza antes de cobrar.',
    'delivery_already_paid': 'Esta entrega ya tiene un cobro activo.',
    'application_tariff_required':
        'El administrador debe configurar el precio por aplicación.',
    'use_current_application_record':
        'Usa la corrección vigente del registro clínico.',
    'expired_lot_blocked':
        'Lote caducado o sin caducidad exigida; dispensación bloqueada.',
    'insufficient_stock':
        'El stock cambió o no alcanza. Actualiza el inventario.',
    'enabled_product_lot_required':
        'Selecciona un lote activo para cada producto antes de registrar el saldo.',
    'sale_lines_required':
        'Agrega al menos un producto o servicio a la venta.',
    'sale_price_changed': 'El precio cambió. Actualiza antes de cobrar.',
    'sale_total_changed':
        'El total no coincide. Revisa el carrito antes de cobrar.',
    'service_version_changed':
        'El servicio cambió. Vuelve a abrir Caja y revisa su precio.',
    'price_below_service_commission':
        'El nuevo precio del catálogo no puede ser menor que la comisión fija configurada.',
    'catalog_service_line_invalid':
        'Un servicio del catálogo aparece repetido o tiene datos inválidos.',
    'closed_shift': 'El turno está cerrado. Abre un turno nuevo.',
    'verified_medication_reference_required':
        'Falta clasificación verificada de la presentación comercial. No se dispensa.',
    'quantified_dispensing_professional_only':
        'Solo un MVZ habilitado puede dispensar este producto.',
    'issued_matching_prescription_required':
        'Selecciona una receta emitida de esta presentación exacta.',
    'ordinary_dispensing_delegation_required':
        'Se requiere permiso vigente del MVZ responsable para este caso.',
    'whole_package_required':
        'La venta por envase requiere una cantidad entera.',
    'cash_discrepancy_reason_required':
        'Explica la diferencia entre efectivo esperado y contado.',
    'product_revision_conflict_or_legacy':
        'El producto cambió o necesita revisión de sus saldos anteriores.',
    'legacy_stock_reconciliation_required':
        'El stock anterior no coincide con los lotes; requiere conciliación antes de habilitarlo.',
    'inventory_admin_required':
        'Esta operación requiere administrador de la clínica.',
    'controlled_reversal_professional_only':
        'Este reverso requiere un administrador con habilitación profesional.',
    'vial_inventory_identity_mismatch':
        'El frasco, producto, lote o unidad no coinciden.',
    'reorder_below_minimum':
        'El punto de reorden debe ser igual o mayor al stock mínimo.',
    'operation_content_changed':
        'La operación anterior tenía otros datos. Actualiza y vuelve a revisar.',
    'invoice_reversed_sale':
        'No se puede solicitar factura de una venta revertida.',
    'invoice_fiscal_data_invalid':
        'Revisa RFC, régimen, código postal, uso de CFDI y correo.',
    'invoice_request_already_processed':
        'Esta solicitud de factura ya fue procesada.',
  };
  for (final e in messages.entries) {
    if (text.contains(e.key)) return e.value;
  }
  return 'No se pudo completar la operación. Comprueba conexión y permisos antes de reintentar.';
}

bool isConfirmedCreditRejection(Object error) {
  if (error is FormatException || error is ArgumentError) return true;
  if (planActionError(error) != null) return true;
  final text = error is PostgrestException
      ? error.message.toLowerCase()
      : error.toString().toLowerCase();
  const confirmedCodes = [
    'explicit_permission_required',
    'inventory_read_permission_required',
    'cash_collection_permission_required',
    'verified_dispensing_permission_required',
    'dispensing_limit_reauthorization_required',
    'dispensing_limit_authority_changed',
    'legacy_delivery_delegation_disabled',
    'dispensing_quantity_authorization_required',
    'dispensing_authorized_quantity_exceeded',
    'application_already_paid',
    'delivery_already_paid',
    'application_tariff_required',
    'use_current_application_record',
    'expired_lot_blocked',
    'insufficient_stock',
    'enabled_product_lot_required',
    'sale_lines_required',
    'sale_price_changed',
    'sale_total_changed',
    'service_version_changed',
    'price_below_service_commission',
    'catalog_service_line_invalid',
    'closed_shift',
    'verified_medication_reference_required',
    'quantified_dispensing_professional_only',
    'issued_matching_prescription_required',
    'ordinary_dispensing_delegation_required',
    'whole_package_required',
    'product_revision_conflict_or_legacy',
    'legacy_stock_reconciliation_required',
    'inventory_admin_required',
    'controlled_reversal_professional_only',
    'vial_inventory_identity_mismatch',
    'reorder_below_minimum',
  ];
  return confirmedCodes.any(text.contains);
}

class SaleScreen extends StatefulWidget {
  const SaleScreen({
    super.key,
    required this.repository,
    required this.shift,
    required this.products,
    required this.prescriptions,
    required this.staff,
    required this.admin,
    this.canUpdateCatalog = false,
    this.creditSupported = false,
    this.actor,
    this.services = const [],
    this.catalogUnavailable = false,
    this.clinicName = 'Clínica veterinaria',
    this.charges = const [],
    this.deliveries = const [],
    this.acts = const [],
    this.scanBarcode,
    this.member,
    this.canReturn = false,
    this.pendingPaymentQa = false,
  });
  final InventoryRepository repository;
  final String shift;
  final List<Map<String, dynamic>> products, prescriptions, staff;
  final bool admin;
  final bool canUpdateCatalog;
  final bool creditSupported;
  final String? actor;
  final List<Map<String, dynamic>> services;
  final bool catalogUnavailable;
  final String clinicName;
  final List<Map<String, dynamic>> charges, deliveries, acts;
  @visibleForTesting
  final Future<String?> Function(BuildContext context)? scanBarcode;
  final ClinicMembership? member;
  final bool canReturn;
  final bool pendingPaymentQa;
  @override
  State<SaleScreen> createState() => _SaleScreenState();
}

class _SaleScreenState extends State<SaleScreen> {
  final lines = <Map<String, dynamic>>[];
  String method = 'efectivo', operation = newOperationId();
  String? error, scanFeedback;
  bool busy = false, reviewed = false, credit = false;
  bool creditOutcomeUncertain = false;
  final initialAmount = TextEditingController(text: '0');
  final debtor = TextEditingController();

  /// Efectivo que entrega el cliente. Solo alimenta el calculo del cambio.
  final received = TextEditingController();

  /// El cambio a entregar, o cuanto falta, segun lo tecleado.
  (String, bool) get cashFeedback {
    if (received.text.isEmpty) {
      return ('Teclea lo que entrega el cliente.', false);
    }
    try {
      final typed = received.text.endsWith('.')
          ? received.text.substring(0, received.text.length - 1)
          : received.text;
      final difference = Money.parse(typed) - total;
      return difference.cents.isNegative
          ? ('Faltan ${Money(-difference.cents).display}', true)
          : ('Cambio: ${difference.display}', false);
    } on FormatException {
      return ('Importe no válido.', true);
    }
  }

  String? creditRetryKey, creditOperation;
  List<Map<String, dynamic>>? creditRetryLines;
  String? creditRetryMethod, creditRetryInitialAmount, creditRetryDebtor;
  bool allowPopAfterVerifiedSale = false;
  String? pendingQaService, pendingQaId, pendingQaAmount, pendingQaMessage;
  bool pendingQaBusy = false;

  @override
  void initState() {
    super.initState();
    if (widget.pendingPaymentQa) loadPendingQa();
  }

  // This is a quote only, separate from credit, inventory and sale posting.
  bool get isPendingQaCart =>
      pendingQaService != null &&
      lines.any((line) => line['catalog_service_id'] == pendingQaService);

  bool get canPreparePendingQa {
    if (busy ||
        pendingQaBusy ||
        credit ||
        creditOutcomeUncertain ||
        !reviewed ||
        method != 'transferencia' ||
        pendingQaId != null ||
        !isPendingQaCart ||
        lines.length != 1) {
      return false;
    }
    final line = lines.single;
    final quantity = Quantity.parse(line['quantity'] as String);
    return quantity.n == quantity.d &&
        line['catalog_price_mode'] == 'solo_venta' &&
        widget.services.any(
          (service) =>
              service['id'] == pendingQaService &&
              Money.parse('${service['price']}').cents == total.cents,
        );
  }

  Future<void> loadPendingQa({bool prepare = false}) async {
    if (pendingQaBusy || busy || (prepare && !canPreparePendingQa)) return;
    final args = <String, dynamic>{'p_shift': widget.shift};
    if (prepare) {
      final line = lines.single;
      args.addAll({
        'p_service': line['catalog_service_id'],
        'p_version': line['catalog_service_version'],
        'p_expected_total': total.decimal,
        'p_operation': operation,
      });
    }
    setState(() {
      pendingQaBusy = true;
      pendingQaMessage = null;
    });
    try {
      final raw = await widget.repository.write('inv_cash_pending_qa', args);
      if (!mounted) return;
      final result = Map<String, dynamic>.from(raw as Map);
      final enabled = result['enabled'] == true;
      final isPending = enabled && result['state'] == 'pending';
      setState(() {
        pendingQaService = enabled ? result['service_id'] as String? : null;
        pendingQaId = isPending ? result['id'] as String : null;
        pendingQaAmount = isPending ? result['total'] as String : null;
        if (enabled && result['state'] == 'expired') {
          pendingQaMessage =
              'La solicitud venció. Revisa el estado antes de crear otra.';
          operation = newOperationId();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        pendingQaMessage = e.toString().contains('cash_pending_qa_already_open')
            ? 'Ya hay una solicitud pendiente. Usa Actualizar estado.'
            : prepare
            ? inventoryError(e)
            : 'La prueba de pago pendiente no está disponible en este turno.';
      });
    } finally {
      if (mounted) setState(() => pendingQaBusy = false);
    }
  }

  Widget pendingQaCard() => VetCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Pago pendiente · solo pruebas'),
        const Text('No genera QR, no registra una venta ni mueve inventario.'),
        if (pendingQaId != null) ...[
          Text('Pendiente de pago: MXN $pendingQaAmount'),
          Text('Referencia: $pendingQaId'),
        ] else
          const Text(
            'Agrega una unidad del servicio de prueba sin cambiar su precio. Selecciona Transferencia y revisa el total.',
          ),
        if (pendingQaMessage != null) Text(pendingQaMessage!),
        OutlinedButton(
          onPressed: canPreparePendingQa
              ? () => loadPendingQa(prepare: true)
              : null,
          child: const Text('Dejar pendiente de pago'),
        ),
        TextButton(
          onPressed: busy || pendingQaBusy ? null : () => loadPendingQa(),
          child: const Text('Actualizar estado'),
        ),
      ],
    ),
  );
  @override
  void dispose() {
    initialAmount.dispose();
    received.dispose();
    debtor.dispose();
    super.dispose();
  }

  bool get creditEligible => lines.every(
    (line) =>
        line['charge_id'] == null &&
        line['delivery_id'] == null &&
        (line['kind'] == 'servicio' ||
            widget.products.any(
              (product) =>
                  product['id'] == line['item_id'] &&
                  product['m8_kind'] == 'producto',
            )),
  );
  Money get total => lines.fold(
    Money(BigInt.zero),
    (a, l) =>
        a +
        Money.parse(
          l['price'] as String,
        ).times(Quantity.parse(l['quantity'] as String)),
  );
  void changed() {
    reviewed = false;
    operation = newOperationId();
    scanFeedback = null;
    // An uncertain credit-sale result survives edits until the same operation
    // is retried or the account is verified; never silently clear the warning.
    if (!creditOutcomeUncertain) error = null;
  }

  Future<void> scanProduct() async {
    final scanFn = widget.scanBarcode;
    final String? code;
    if (scanFn != null) {
      code = await scanFn(context);
    } else {
      code = await Navigator.push<String>(
        context,
        MaterialPageRoute(builder: (_) => const BarcodeScreen()),
      );
    }
    if (!mounted || code == null) return;
    await addByCode(code);
  }

  Future<void> enterBarcode() async {
    final controller = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ingresar código de barras'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Código del producto'),
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text),
            child: const Text('Buscar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || code == null || code.trim().isEmpty) return;
    await addByCode(code);
  }

  Future<void> addByCode(String code) async {
    final normalized = code.trim();
    final matches = widget.products
        .where(
          (p) =>
              p['m8_enabled'] == true &&
              p['active'] == true &&
              (p['codigo_barras']?.toString().trim() == normalized ||
                  p['barcode']?.toString().trim() == normalized),
        )
        .toList();
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (matches.length != 1) {
      final message = matches.isEmpty
          ? 'No encontré un producto activo con el código escaneado. Revisa el código de barras en inventario.'
          : 'El código de barras está asignado a más de un producto. Corrige el inventario antes de vender.';
      setState(() => scanFeedback = message);
      // Mostrar solo el resultado más reciente del escáner.
      messenger.clearSnackBars();
      messenger.showSnackBar(SnackBar(content: Text(message)));
      return;
    }
    // Un escaneo válido sustituye cualquier aviso de un escaneo anterior.
    messenger.clearSnackBars();
    setState(() => scanFeedback = null);
    // La venta sigue el flujo existente: lote, cantidad, revisión y cobro.
    // Escanear por sí solo no modifica el inventario.
    await addProduct(matches.single);
  }

  Future<void> addProduct(Map<String, dynamic> p) async {
    final lots = (p['lots'] as List)
        .map((e) => Map<String, dynamic>.from(e))
        .where(
          (l) =>
              l['expired'] != true &&
              Quantity.parse(l['cantidad'] as String).positive,
        )
        .toList();
    final rx = widget.prescriptions
        .where((r) => r['product_version_id'] == p['medication_version_id'])
        .toList();
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => RxEntryScreen(
          title: 'Agregar ${p['nombre']}',
          fields: [
            RxField(
              'lot',
              'Lote exacto',
              type: 'select',
              required: true,
              options: {
                for (final l in lots)
                  l['id'] as String:
                      '${l['lote']} · ${l['cantidad']} · ${l['caducidad'] ?? 'sin fecha'}',
              },
            ),
            const RxField(
              'quantity',
              'Cantidad de stock (no dosis)',
              type: 'quantity',
              required: true,
            ),
            if (p['m8_kind'] == 'farmaco')
              RxField(
                'rx',
                'Receta emitida / producto exacto',
                type: 'select',
                required: true,
                options: {
                  for (final r in rx)
                    r['id'] as String:
                        '${r['folio'] ?? 'Receta ordinaria'} · ${r['prescription_id']}',
                },
              ),
          ],
          submit: (d, _) async {
            final q = Quantity.parse(d['quantity'] as String);
            if (['unidad', 'frasco', 'caja'].contains(p['stock_unit']) &&
                q.n % q.d != BigInt.zero) {
              throw const FormatException('Cantidad entera por envase.');
            }
            final lot = lots.firstWhere((l) => l['id'] == d['lot']);
            final already = lines
                .where((l) => l['lot_id'] == lot['id'])
                .fold(
                  Quantity.parse('0'),
                  (a, l) => Quantity(
                    a.n * Quantity.parse(l['quantity']).d +
                        Quantity.parse(l['quantity']).n * a.d,
                    a.d * Quantity.parse(l['quantity']).d,
                  ),
                );
            if (Quantity(
                  already.n * q.d + q.n * already.d,
                  already.d * q.d,
                ).compareTo(Quantity.parse(lot['cantidad'])) >
                0) {
              throw const FormatException(
                'El lote no alcanza para el carrito.',
              );
            }
            setState(() {
              lines.add({
                'kind': 'producto',
                'item_id': p['id'],
                'lot_id': lot['id'],
                'quantity': d['quantity'],
                'price': p['precio_venta'],
                'prescription_item_id': d['rx'],
                'display': p['nombre'],
                'lot_display': lot['lote'],
                'unit': p['stock_unit'],
              });
              changed();
            });
          },
        ),
      ),
    );
  }

  Future<void> addService() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => RxEntryScreen(
          title: 'Servicio manual',
          fields: [
            const RxField('name', 'Servicio', required: true),
            const RxField(
              'quantity',
              'Cantidad',
              type: 'quantity',
              required: true,
            ),
            const RxField('price', 'Precio unitario MXN', required: true),
            const RxField('cost', 'Costo TOTAL capturado MXN', required: true),
          ],
          submit: (d, _) async {
            for (final key in ['price', 'cost']) {
              d[key] = Money.parse(d[key] as String).decimal;
            }
            setState(() {
              lines.add({
                ...d,
                'commission': '0.00',
                'kind': 'servicio',
                'display': d['name'],
              });
              changed();
            });
          },
        ),
      ),
    );
  }

  Future<void> addCatalogService(Map<String, dynamic> service) async {
    if (lines.any((line) => line['catalog_service_id'] == service['id'])) {
      setState(
        () => error =
            'Ese servicio ya está en la nota. Elimínalo para cambiar su precio.',
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => RxEntryScreen(
          title: '${service['name']} · precio para esta venta',
          initial: {
            'price': '${service['price']}',
            'quantity': '1',
            'cost': '0',
          },
          fields: [
            const RxField(
              'quantity',
              'Cantidad',
              type: 'quantity',
              required: true,
            ),
            const RxField(
              'price',
              'Precio unitario de esta venta MXN',
              required: true,
            ),
            const RxField('cost', 'Costo TOTAL interno MXN', required: true),
            RxField(
              'price_mode',
              'Qué hacer con el precio del catálogo',
              type: 'select',
              required: true,
              options: {
                'solo_venta': 'Usar solo en esta venta',
                if (widget.canUpdateCatalog)
                  'actualizar_catalogo':
                      'Actualizar precio para ventas futuras',
              },
            ),
          ],
          submit: (data, _) async {
            final price = Money.parse(data['price'] as String);
            if (price.cents <= BigInt.zero) {
              throw const FormatException('El precio debe ser mayor que cero.');
            }
            final cost = Money.parse(data['cost'] as String);
            final quantity = Quantity.parse(data['quantity'] as String);
            if (!quantity.positive) {
              throw const FormatException(
                'La cantidad debe ser mayor que cero.',
              );
            }
            setState(() {
              lines.add({
                'kind': 'servicio',
                'catalog_service_id': service['id'],
                'catalog_service_version': service['version'],
                'catalog_price_mode': data['price_mode'],
                'name': service['name'],
                'display': service['name'],
                'quantity': data['quantity'],
                'price': price.decimal,
                'cost': cost.decimal,
                'commission': '0.00',
              });
              changed();
            });
          },
        ),
      ),
    );
  }

  Future<void> post() async {
    if (isPendingQaCart || pendingQaBusy) return;
    // Once an earlier request has an uncertain result, even a later server
    // rejection cannot prove that the original transaction did not commit.
    final retryingUncertainCredit = credit && creditOutcomeUncertain;
    setState(() {
      busy = true;
      if (!creditOutcomeUncertain) error = null;
    });
    var writeAttempted = false;
    var writeSucceeded = false;
    try {
      final args = <String, dynamic>{
        'p_shift': widget.shift,
        'p_method': method,
        'p_lines': [
          for (final l in lines)
            Map<String, dynamic>.from(l)
              ..remove('display')
              ..remove('lot_display')
              ..remove('unit'),
        ],
        'p_expected_total': total.decimal,
      };
      if (creditOutcomeUncertain && !credit) {
        throw const FormatException(
          'El resultado de la venta con saldo anterior sigue sin confirmarse. Reactiva la venta con saldo y reintenta exactamente los mismos datos, o verifica la cuenta antes de continuar.',
        );
      }
      if (credit) {
        if (!creditEligible) {
          throw const FormatException(
            'Los abonos de esta versión admiten productos no farmacológicos y servicios; excluyen medicamentos, aplicaciones y entregas clínicas.',
          );
        }
        final initial = Money.parse(initialAmount.text);
        if (initial.cents >= total.cents || debtor.text.trim().isEmpty) {
          throw const FormatException(
            'El abono debe ser menor al total. Indica a quién corresponde el saldo.',
          );
        }
        args.addAll({
          'p_initial_amount': initial.decimal,
          'p_debtor': debtor.text.trim(),
          'p_actor': widget.actor,
        });
        final key = jsonEncode(args);
        if (creditOutcomeUncertain && key != creditRetryKey) {
          throw const FormatException(
            'El resultado de la venta con saldo anterior sigue sin confirmarse. No cambies los datos; reintenta exactamente la misma operación o verifica la cuenta antes de continuar.',
          );
        }
        if (key != creditRetryKey) {
          creditRetryKey = key;
          creditOperation = newOperationId();
          creditRetryLines = lines
              .map((line) => Map<String, dynamic>.from(line))
              .toList();
          creditRetryMethod = method;
          creditRetryInitialAmount = initialAmount.text;
          creditRetryDebtor = debtor.text;
        }
      }
      args['p_operation'] = credit ? creditOperation : operation;
      writeAttempted = true;
      final saleId = await widget.repository.write(
        credit
            ? 'inv_sale_credit_post'
            : lines.any((line) => line['catalog_service_id'] != null)
            ? 'inv_catalog_service_sale_post'
            : 'inv_sale_post',
        args,
      );
      writeSucceeded = true;
      if (mounted) {
        setState(() {
          creditOutcomeUncertain = false;
          creditRetryKey = null;
          creditOperation = null;
          creditRetryLines = null;
          creditRetryMethod = null;
          creditRetryInitialAmount = null;
          creditRetryDebtor = null;
          error = null;
          scanFeedback = null;
        });
        await receiptActions('$saleId');
        if (mounted) Navigator.pop(context, true);
      }
    } catch (e) {
      final confirmedRejection =
          credit &&
          writeAttempted &&
          !writeSucceeded &&
          isConfirmedCreditRejection(e);
      if (mounted) {
        setState(() {
          if (confirmedRejection && !retryingUncertainCredit) {
            // A deterministic rejection on a first attempt permits a fresh
            // operation. It cannot clear an operation already known uncertain.
            creditOutcomeUncertain = false;
            creditRetryKey = null;
            creditOperation = null;
            creditRetryLines = null;
            creditRetryMethod = null;
            creditRetryInitialAmount = null;
            creditRetryDebtor = null;
          } else if (credit && writeAttempted && !writeSucceeded) {
            creditOutcomeUncertain = true;
          }
          error = credit &&
                  writeAttempted &&
                  !writeSucceeded &&
                  (retryingUncertainCredit || !confirmedRejection)
              ? 'No se confirmó el registro. Revisa las cuentas antes de iniciar otra venta; reintentar los mismos datos conserva la operación.'
              : e is FormatException
              ? e.message
              : inventoryError(e);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> receiptActions(String saleId) async {
    try {
      final bytes = await buildReceipt(saleId);
      if (!mounted) return;
      final action = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Venta registrada'),
          content: Text(
            'Folio: $saleId\nPuedes imprimir o compartir la nota en PDF por WhatsApp.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'close'),
              child: const Text('Terminar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'print'),
              child: const Text('Imprimir nota'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, 'share'),
              child: const Text('Compartir · WhatsApp'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'invoice'),
              child: const Text('Solicitar factura'),
            ),
          ],
        ),
      );
      if (action == 'print') {
        await Printing.layoutPdf(onLayout: (_) async => bytes);
      } else if (action == 'share') {
        await Printing.sharePdf(
          bytes: bytes,
          filename: 'nota-venta-$saleId.pdf',
        );
      } else if (action == 'invoice' && mounted) {
        await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => RxEntryScreen(
              title: 'Solicitud de factura · $saleId',
              fields: const [
                RxField(
                  'fiscal_name',
                  'Nombre o razón social fiscal',
                  required: true,
                ),
                RxField('rfc', 'RFC', required: true),
                RxField(
                  'fiscal_regime',
                  'Régimen fiscal (3 dígitos)',
                  required: true,
                ),
                RxField('postal_code', 'Código postal fiscal', required: true),
                RxField(
                  'cfdi_use',
                  'Uso de CFDI (clave de 3 caracteres)',
                  required: true,
                ),
                RxField('email', 'Correo para enviar CFDI', required: true),
              ],
              submit: (data, _) async {
                try {
                  await widget.repository.write('inv_invoice_request', {
                    'p_sale': saleId,
                    'p_data': data,
                  });
                } catch (e) {
                  throw FormatException(inventoryError(e));
                }
              },
            ),
          ),
        );
      }
    } catch (_) {
      // La venta ya fue registrada; un fallo al crear o compartir el PDF no la revierte.
    }
  }

  Future<Uint8List> buildReceipt(String saleId) async {
    final font = pw.Font.ttf(
      await rootBundle.load('assets/fonts/DejaVuSans.ttf'),
    );
    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(base: font, bold: font),
    );
    pdf.addPage(
      pw.Page(
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              widget.clinicName,
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              'Nota de venta',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text('Folio: $saleId'),
            pw.Text('Fecha: ${DateTime.now().toLocal()}'),
            pw.SizedBox(height: 16),
            for (final line in lines)
              pw.Text(
                '${line['display']} · ${line['quantity']} × ${Money.parse(line['price'] as String).display} = ${Money.parse(line['price'] as String).times(Quantity.parse(line['quantity'] as String)).display}',
              ),
            pw.Divider(),
            pw.Text(
              'Total a pagar: ${total.display}',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
            ),
            if (credit) ...[
              pw.Text(
                'Cobrado ahora: ${Money.parse(initialAmount.text).display}',
              ),
              pw.Text(
                'Saldo pendiente: ${(total - Money.parse(initialAmount.text)).display}',
              ),
              pw.Text('Cuenta: ${debtor.text.trim()}'),
            ],
            pw.Text('Método de pago: $method'),
            pw.Text('Nota interna de venta. No es factura fiscal.'),
          ],
        ),
      ),
    );
    return pdf.save();
  }

  Future<void> resolveUncertainCreditSale() async {
    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Verifica el resultado de la venta'),
        content: const Text(
          'La respuesta del servidor no confirmó si la venta con saldo quedó registrada. '
          'Revisa manualmente el historial de ventas y la cuenta. Puedes abrir Cuentas y abonos '
          'sin cerrar esta venta; esta pantalla no comprueba el resultado automáticamente.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'blocked'),
            child: const Text('Seguir bloqueada'),
          ),
          if (widget.member != null)
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, 'accounts'),
              child: const Text('Abrir cuentas y abonos'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'exists'),
            child: const Text('La venta sí existe'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, 'not_found'),
            child: const Text('No aparece; reintentar mismos datos'),
          ),
        ],
      ),
    );
    if (!mounted || result == null || result == 'blocked') return;
    if (result == 'accounts' && widget.member != null) {
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => CreditAccountsScreen(
            repository: widget.repository,
            member: widget.member!,
            shift: widget.shift,
            canReturn: widget.canReturn,
          ),
        ),
      );
      if (mounted) {
        setState(() {
          error = 'El resultado de la venta sigue sin confirmarse. Revisa Cuentas y abonos; cualquier reintento conservará la operación original.';
        });
      }
      return;
    }
    if (result == 'exists') {
      // Close and refresh the caller instead of posting a possible duplicate.
      setState(() {
        creditOutcomeUncertain = false;
        allowPopAfterVerifiedSale = true;
      });
      await WidgetsBinding.instance.endOfFrame;
      if (mounted) Navigator.pop(context, true);
      return;
    }
    if (result == 'not_found') {
      final snapshot = creditRetryLines;
      if (snapshot == null || creditRetryKey == null || creditOperation == null) {
        setState(() {
          error = 'No se pudo restaurar la operación original. Mantén el bloqueo y consulta el historial antes de continuar.';
        });
        return;
      }
      setState(() {
        lines
          ..clear()
          ..addAll(snapshot.map((line) => Map<String, dynamic>.from(line)));
        method = creditRetryMethod ?? method;
        initialAmount.text = creditRetryInitialAmount ?? initialAmount.text;
        debtor.text = creditRetryDebtor ?? debtor.text;
        credit = true;
        reviewed = false;
        scanFeedback = null;
        // Keep the original operation key and payload. A retry must be
        // idempotent even if the first result is not visible yet.
        error = 'El resultado sigue sin confirmarse. Se restauraron los datos originales; revisa y reintenta exactamente esta operación.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<bool>(
    canPop: !creditOutcomeUncertain || allowPopAfterVerifiedSale,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop && creditOutcomeUncertain) {
        resolveUncertainCreditSale();
      }
    },
    child: Scaffold(
    appBar: AppBar(title: const Text('Punto de venta')),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const ClinicalPanel(
            'Venta interna · MXN',
            Icons.point_of_sale,
            accent: VetColors.brandSky,
            children: [
              Text(
                'Precios finales. No se genera factura fiscal. Al registrar, el servidor verifica lote, caducidad, existencias, precio y permisos.',
              ),
            ],
          ),
          if (widget.catalogUnavailable)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'El catálogo de servicios no está disponible en esta base de datos. Puedes registrar una venta manual; para elegir un servicio guardado, comprueba la función inv_catalog_services del SQL 14F.',
              ),
            ),
          OutlinedButton.icon(
            style: ActionPastel.sky.inTheme(context),
            onPressed: busy ? null : scanProduct,
            icon: const Icon(VetIcons.qrScan),
            label: const Text('Escanear producto para la nota de venta'),
          ),
          TextButton.icon(
            onPressed: busy ? null : enterBarcode,
            icon: const Icon(VetIcons.keyboard),
            label: const Text('Ingresar código de barras'),
          ),
          for (final p in widget.products.where(
            (p) => p['m8_enabled'] == true && p['active'] == true,
          ))
            ListTile(
              title: Wrap(
                spacing: 8,
                children: [
                  Text('${p['nombre']}'),
                  Text(Money.parse(p['precio_venta']).display,
                      style: Theme.of(context).textTheme.titleSmall),
                ],
              ),
              subtitle: Text('Disponible: ${p['available_stock'] ?? 'sin dato'} ${p['stock_unit']} · Total: ${p['stock']} ${p['stock_unit']}'),
              trailing: IconButton(
                tooltip: 'Agregar al carrito',
                onPressed: busy ? null : () => addProduct(p),
                icon: const Icon(VetIcons.cart),
              ),
            ),
          if (widget.admin)
            for (final service in widget.services.where(
              (s) => s['active'] == true,
            ))
              ListTile(
                title: Text(
                  '${service['name']} · ${Money.parse('${service['price']}').display}',
                ),
                subtitle: const Text(
                  'Puedes usar otro precio solo en esta venta.',
                ),
                trailing: IconButton(
                  tooltip: 'Agregar servicio del catálogo',
                  onPressed: busy ? null : () => addCatalogService(service),
                  icon: const Icon(VetIcons.cart),
                ),
              ),
          if (widget.admin)
            TextButton(
              onPressed: busy ? null : addService,
              child: const Text('Agregar servicio manual sin comisión'),
            ),
          if ([...widget.charges, ...widget.acts, ...widget.deliveries].any((e) => e['paid'] != true))
            const Text(
            'Cobrar aplicaciones y entregas ya registradas (sin descontar stock de nuevo)',
          ),
          for (final entry in [
            ...widget.charges
                .where((c) => c['paid'] != true)
                .map((c) => (c, 'charge_id')),
            ...widget.acts
                .where((c) => c['paid'] != true)
                .map((c) => (c, 'service_act_id')),
            ...widget.deliveries
                .where((c) => c['paid'] != true)
                .map((c) => (c, 'delivery_id')),
          ])
            ListTile(
              title: Text(
                '${entry.$1['name']} · ${displayMoney(entry.$1['price'])}',
              ),
              trailing: IconButton(
                onPressed: busy
                    ? null
                    : () {
                        if (lines.any((l) => l[entry.$2] == entry.$1['id'])) {
                          return;
                        }
                        setState(() {
                          lines.add({
                            'kind': 'servicio',
                            entry.$2: entry.$1['id'],
                            'quantity': '1',
                            'price': entry.$1['price'],
                            'display': entry.$1['name'],
                          });
                          changed();
                        });
                      },
                icon: const Icon(VetIcons.add),
              ),
            ),

          const SizedBox(height: 12),
          ClinicalPanel(
            'Carrito · ${lines.length}',
            Icons.shopping_cart_outlined,
            accent: VetColors.mint,
            children: [
              if (lines.isEmpty)
                const Text(
                  'Agrega un producto o servicio para iniciar la venta.',
                ),
              for (var index = 0; index < lines.length; index++) ...[
                if (index > 0) const Divider(),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        lines[index]['display'].toString(),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Quitar del carrito',
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              lines.removeAt(index);
                              changed();
                            }),
                      icon: const Icon(VetIcons.trash),
                    ),
                  ],
                ),
                if (lines[index]['lot_display'] != null)
                  Text("Lote · ${lines[index]['lot_display']}"),
                CashAmount(
                  "${lines[index]['quantity']} ${lines[index]['unit'] ?? 'servicio'} × ${Money.parse(lines[index]['price']).display}",
                  Money.parse(
                    lines[index]['price'],
                  ).times(Quantity.parse(lines[index]['quantity'])).display,
                ),
              ],
            ],
          ),
          CashSummary(
            icon: VetIcons.receipt,
            title: 'Total a pagar',
            amount: total.display,
            details: const [
              'Las comisiones son internas y no se suman al total del cliente.',
            ],
          ),
          const SizedBox(height: 16),
          if (widget.creditSupported && widget.actor != null) ...[
            SwitchListTile(
              value: credit,
              title: const Text('Registrar abono y dejar saldo pendiente'),
              subtitle: const Text(
                'Productos no farmacológicos y servicios. No repite movimientos de inventario.',
              ),
              onChanged: busy || (!credit && !creditEligible)
                  ? null
                  : (value) => setState(() {
                      credit = value;
                      changed();
                    }),
            ),
            if (credit) ...[
              TextField(
                controller: debtor,
                enabled: !busy,
                maxLength: 200,
                decoration: const InputDecoration(
                  labelText: 'Titular o referencia de la cuenta',
                ),
                onChanged: (_) => setState(changed),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: initialAmount,
                enabled: !busy,
                decoration: const InputDecoration(
                  labelText: 'Abono recibido ahora',
                  floatingLabelBehavior: FloatingLabelBehavior.always,
                  suffixText: 'MXN',
                  hintText: '0 si no hay pago',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) => setState(changed),
              ),
              const Text(
                'La comisión de servicios queda pendiente hasta cobrar el total neto de la venta.',
              ),
            ],
          ],
          // El metodo de pago pasa de lista desplegable a tres mosaicos,
          // como en la maqueta de Caja: se ve cual esta elegido sin abrir
          // nada. Los valores que viajan al servidor son los mismos.
          const VetSectionHeader(title: 'Método de pago', icon: VetIcons.wallet, bareIcon: true, accent: VetColors.violet),
          NeuStatRow(
            children: [
              for (final option in const [
                ('efectivo', 'Efectivo', VetIcons.banknote, VetColors.turquoise),
                ('tarjeta', 'Tarjeta', VetIcons.creditCard, VetColors.brandSky),
                (
                  'transferencia',
                  'Transferencia',
                  VetIcons.swapHoriz,
                  VetColors.lilac,
                ),
              ])
                NeuStatTile(
                  key: ValueKey('metodo-${option.$1}'),
                  icon: option.$3,
                  color: option.$4,
                  label: option.$2,
                  selected: method == option.$1,
                  tintedSelection: true,
                  onTap: busy
                      ? null
                      : () => setState(() {
                          if (method == option.$1) return;
                          method = option.$1;
                          changed();
                        }),
                ),
            ],
          ),
          // Ayuda de mostrador, no un dato de la venta: lo que entrega el
          // cliente y el cambio que le toca. No se envia al servidor ni
          // cambia el total; solo evita hacer la resta de memoria.
          if (method == 'efectivo' && !credit && lines.isNotEmpty) ...[
            const SizedBox(height: 16),
            VetCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const VetSectionHeader(
                    title: 'Efectivo recibido',
                    icon: VetIcons.banknote,
                    bareIcon: true,
                    accent: VetColors.mint,
                  ),
                  Text(
                    received.text.isEmpty ? 'MXN 0' : 'MXN ${received.text}',
                    key: const ValueKey('efectivo-recibido'),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  Builder(
                    builder: (context) {
                      final (label, warning) = cashFeedback;
                      final theme = Theme.of(context);
                      final ink = warning
                          ? theme.colorScheme.error
                          : theme.colorScheme.primary;
                      return Container(
                        margin: const EdgeInsets.symmetric(vertical: 8),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: ink.withValues(alpha: .08),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              warning
                                  ? Icons.error_outline_rounded
                                  : VetIcons.banknote,
                              color: ink,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                label,
                                key: const ValueKey('cambio'),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: ink,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  Text(
                    'Solo para calcular el cambio; no se guarda en la venta.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  NeuKeypad(
                    controller: received,
                    enabled: !busy,
                    onChanged: () => setState(() {}),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: reviewed,
            title: const Text(
              'Revisé cantidades de venta, lotes, receta y total a cobrar.',
            ),
            onChanged: busy
                ? null
                : (v) => setState(() => reviewed = v ?? false),
          ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (scanFeedback != null)
            Text(
              scanFeedback!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (widget.pendingPaymentQa &&
              (pendingQaService != null || pendingQaMessage != null))
            pendingQaCard(),
          if (creditOutcomeUncertain)
            OutlinedButton.icon(
              onPressed: busy ? null : resolveUncertainCreditSale,
              icon: const Icon(VetIcons.clipboardChecks),
              label: const Text('Verificar resultado de la venta'),
            ),
          FilledButton.icon(
            icon: const Icon(VetIcons.receipt, size: 18),
            onPressed: busy ||
                    !reviewed ||
                    lines.isEmpty ||
                    pendingQaBusy ||
                    isPendingQaCart ||
                    (creditOutcomeUncertain && !credit)
                ? null
                : post,
            label: Text(
              busy
                  ? 'Registrando…'
                  : credit
                  ? 'Registrar venta con saldo'
                  : 'Registrar venta y pago',
            ),
          ),
        ],
      ),
    ),
    ),
  );
}
