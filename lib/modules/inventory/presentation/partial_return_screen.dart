import '../../../vet_ui/clinical_panel.dart';
import 'cash_summary.dart';
import '../../doses/domain/quantity.dart';

import 'package:flutter/material.dart';

import '../../auth/domain/clinic_membership.dart';
import '../../patients/presentation/patient_view_model.dart'
    show newOperationId;
import '../domain/inventory_repository.dart';
import '../domain/partial_return.dart';
import '../domain/inventory_models.dart';

class PartialReturnScreen extends StatefulWidget {
  const PartialReturnScreen({
    super.key,
    required this.repository,
    required this.member,
    required this.sale,
    required this.shift,
  });
  final InventoryRepository repository;
  final ClinicMembership member;
  final String sale, shift;
  @override
  State<PartialReturnScreen> createState() => _PartialReturnScreenState();
}

class _PartialReturnScreenState extends State<PartialReturnScreen> {
  final quantity = TextEditingController(), reason = TextEditingController();
  List<Map<String, dynamic>>? lines;
  Map<String, dynamic>? selected, account;
  bool advancedContract = false;
  String method = 'efectivo';
  bool busy = false, restock = false, confirmed = false;
  String? error, retryKey, operation;
  @override
  void initState() {
    super.initState();
    load();
  }

  int generation = 0;
  bool current(int revision) => mounted && generation == revision;
  @override
  void didUpdateWidget(covariant PartialReturnScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.member.userId != widget.member.userId ||
        oldWidget.member.clinicId != widget.member.clinicId ||
        oldWidget.sale != widget.sale ||
        oldWidget.shift != widget.shift ||
        oldWidget.repository != widget.repository) {
      generation++;
      lines = null;
      selected = null;
      account = null;
      advancedContract = false;
      busy = false;
      restock = false;
      confirmed = false;
      error = null;
      retryKey = null;
      operation = null;
      quantity.clear();
      reason.clear();
      load();
    }
  }

  @override
  void dispose() {
    quantity.dispose();
    reason.dispose();
    super.dispose();
  }

  Future<void> load() async {
    final revision = ++generation;
    setState(() {
      lines = null;
      selected = null;
      account = null;
      advancedContract = false;
      restock = false;
      busy = true;
      confirmed = false;
      error = null;
      retryKey = null;
      operation = null;
      quantity.clear();
    });
    try {
      final raw = Map<String, dynamic>.from(
        await widget.repository.read('inv_sale_return_workspace', {
              'p_sale': widget.sale,
              'p_shift': widget.shift,
            })
            as Map,
      );
      if (!current(revision)) return;
      if (raw['clinic_id'] != widget.member.clinicId ||
          raw['actor_id'] != widget.member.userId) {
        throw StateError('session_changed');
      }
      if (current(revision)) {
        if (raw['schema_version'] != 3) {
          throw StateError('return_client_upgrade_required');
        }
        advancedContract = true;
        account = advancedContract
            ? Map<String, dynamic>.from(raw['account'] as Map)
            : null;
        setState(
          () => lines = (raw['lines'] as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList(),
        );
      }
    } catch (failure) {
      if (current(revision)) {
        setState(
          () => error =
              failure is StateError &&
                  failure.message == 'return_client_upgrade_required'
              ? 'La versión de devoluciones de la app y del servidor no coincide. Actualiza la app o solicita revisar la actualización del servidor.'
              : 'Esta venta no está disponible para devolución parcial. Requiere turno propio abierto y permisos; se admiten productos no farmacológicos y servicios, con permisos adicionales para servicios.',
        );
      }
    } finally {
      if (current(revision)) setState(() => busy = false);
    }
  }

  void changed() => setState(() {
    confirmed = false;
    error = null;
  });
  Future<void> submit() async {
    if (busy || !confirmed || selected == null) return;
    final revision = generation;
    try {
      final amount = partialReturnQuote(selected!, quantity.text);
      final advanced = advancedContract
          ? saleReturnQuote(selected!, quantity.text, account!)
          : null;
      if (reason.text.trim().isEmpty) {
        throw const FormatException('Indica el motivo de la devolución.');
      }
      final canonical = Quantity.parse(
        quantity.text,
      ).display(places: 9).replaceAll(',', '.');
      final key =
          '${selected!['id']}|$canonical|$method|$restock|${reason.text.trim()}|${amount.decimal}|${advanced?.refund.decimal}|${advanced?.commission.decimal}|${selected!['returned_quantity']}';
      if (retryKey != key) {
        retryKey = key;
        operation = newOperationId();
      }
      setState(() {
        busy = true;
        error = null;
      });
      await widget.repository.write('inv_sale_return_v3', {
        'p_sale': widget.sale,
        'p_shift': widget.shift,
        'p_line': selected!['id'],
        'p_quantity': canonical,
        'p_method': method,
        'p_restock': restock,
        'p_reason': reason.text.trim(),
        'p_expected_amount': amount.decimal,
        'p_expected_returned_quantity': Quantity.parse(
          '${selected!['returned_quantity']}',
        ).display(places: 9).replaceAll(',', '.'),
        if (advanced != null) ...{
          'p_expected_refund': advanced.refund.decimal,
          'p_expected_commission': advanced.commission.decimal,
        },
        'p_actor': widget.member.userId,
        'p_operation': operation,
      });
      if (mounted && revision == generation) Navigator.pop(context, true);
    } on FormatException catch (e) {
      if (current(revision)) setState(() => error = e.message);
    } catch (e) {
      if (current(revision)) {
        if (e.toString().contains('return_workspace_changed') ||
            e.toString().contains('return_amount_changed')) {
          setState(() {
            confirmed = false;
            error =
                'La venta o el saldo cambiaron. Actualiza venta y saldo antes de registrar otra devolución.';
          });
          return;
        }
        setState(
          () => error =
              'No se confirmó el registro. Revisa el historial antes de cambiar datos o iniciar otra devolución; reintentar los mismos datos conserva la operación.',
        );
      }
    } finally {
      if (current(revision)) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Money? quote;
    SaleReturnQuote? advanced;
    if (selected != null && quantity.text.isNotEmpty) {
      try {
        quote = partialReturnQuote(selected!, quantity.text);
        if (advancedContract) {
          advanced = saleReturnQuote(selected!, quantity.text, account!);
        }
      } on FormatException {
        /* Shown on submission. */
      }
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Devolución por líneas')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Solo productos no farmacológicos y servicios, incluso en ventas mixtas. Primero se reduce el saldo pendiente y se reembolsa el excedente. El registro clínico se conserva. Los servicios requieren administración y ajustan su comisión proporcionalmente.',
          ),
          TextButton(
            onPressed: busy ? null : load,
            child: const Text('Actualizar venta y saldo'),
          ),
          if (busy || lines == null && error == null)
            const LinearProgressIndicator(),
          if (lines != null) ...[
            ClinicalPanel(
              'Detalle de la devolución',
              Icons.assignment_return_outlined,
              children: [
                DropdownButtonFormField<Map<String, dynamic>>(
                  key: ValueKey(generation),
                  initialValue: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Línea de la venta',
                  ),
                  items: [
                    for (final line in lines!)
                      DropdownMenuItem(
                        value: line,
                        child: Text(
                          line['lot'] == null
                              ? '${line['name']}'
                              : '${line['name']} · lote ${line['lot']}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (value) => setState(() {
                          selected = value;
                          restock = false;
                          quantity.clear();
                          confirmed = false;
                          error = null;
                        }),
                ),
                const SizedBox(height: 12),
                if (selected != null)
                  Text(
                    'Vendida: ${selected!['quantity']} ${selected!['unit']} · Ya devuelta: ${selected!['returned_quantity']}',
                  ),
                const SizedBox(height: 14),
                TextField(
                  controller: quantity,
                  enabled: !busy,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Cantidad a devolver',
                  ),
                  onChanged: (_) => changed(),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reason,
                  enabled: !busy,
                  maxLength: 1000,
                  decoration: const InputDecoration(labelText: 'Motivo'),
                  onChanged: (_) => changed(),
                ),
                DropdownButtonFormField<String>(
                  initialValue: method,
                  decoration: const InputDecoration(
                    labelText: 'Medio del importe devuelto',
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'efectivo',
                      child: Text('Efectivo'),
                    ),
                    DropdownMenuItem(value: 'tarjeta', child: Text('Tarjeta')),
                    DropdownMenuItem(
                      value: 'transferencia',
                      child: Text('Transferencia'),
                    ),
                  ],
                  onChanged: busy
                      ? null
                      : (value) => setState(() {
                          method = value ?? method;
                          confirmed = false;
                        }),
                ),
              ],
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: restock,
              title: const Text(
                'Mercancía físicamente devuelta y apta para reingresar al mismo lote',
              ),
              onChanged: busy || selected?['kind'] == 'servicio'
                  ? null
                  : (value) => setState(() {
                      restock = value ?? false;
                      confirmed = false;
                    }),
            ),
            if (advanced != null)
              ClinicalPanel(
                'Ajuste de la venta',
                Icons.payments_outlined,
                children: [
                  Text('Importe cancelado: ${advanced.credit.display}'),
                  Text(
                    'Reducción del saldo pendiente: ${advanced.balanceReduction.display}',
                  ),
                  CashAmount(
                    'Dinero a devolver al cliente',
                    advanced.refund.display,
                    emphasis: true,
                  ),
                  Text(
                    'Ajuste proporcional de comisión: ${advanced.commission.display}',
                  ),
                  const Text(
                    'Los costos del servicio y su registro clínico se conservan. Un reintegro del colaborador se registra por separado.',
                  ),
                ],
              )
            else if (quote != null)
              CashSummary(
                title: 'Importe a registrar',
                amount: quote.display,
                icon: Icons.payments_outlined,
                details: const [],
              ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: confirmed,
              title: Text(
                advancedContract
                    ? 'Confirmo cantidad, motivo, saldo, comisión y dinero devuelto al cliente'
                    : 'Confirmo cantidad, motivo e importe que devolví al cliente',
              ),
              onChanged: busy
                  ? null
                  : (value) => setState(() => confirmed = value ?? false),
            ),
            FilledButton(
              onPressed: busy || !confirmed || selected == null ? null : submit,
              child: const Text('Registrar devolución'),
            ),
          ],
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }
}
