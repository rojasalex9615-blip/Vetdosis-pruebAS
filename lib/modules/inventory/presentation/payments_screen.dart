import '../../identity/domain/identity_repository.dart';
import '../../exports/domain/branded_export.dart';
import '../../exports/presentation/branded_export_action.dart';
import '../../ai/domain/ai_repository.dart';
import '../../ai/domain/operational_tools.dart';
import '../../ai/presentation/request_ai_draft.dart';
import 'payments_view_model.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../auth/domain/clinic_membership.dart';
import '../../backup/domain/backup_archive.dart';
import '../../prescribing/presentation/rx_entry_screen.dart';
import '../domain/inventory_repository.dart';
import '../../../vet_ui/vet_icons.dart';

class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({
    super.key,
    required this.repository,
    required this.member,
    this.identity,
    this.ai,
    this.operationalDraft,
  });
  final InventoryRepository repository;
  final ClinicMembership member;
  final IdentityRepository? identity;
  final AiRepository? ai;
  final OperationalDraftLoader? operationalDraft;
  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  late PaymentsViewModel model;
  PaymentsViewModel createModel() =>
      PaymentsViewModel(widget.repository, widget.member.clinicId);
  String filter = 'todos';
  bool get busy => model.busy;
  String? get error => model.error;
  bool get admin => widget.member.role == ClinicRole.admin;
  OperationalAiGateway? get operationalGateway => widget.ai is OperationalAiGateway
      ? widget.ai as OperationalAiGateway
      : null;
  List<Map<String, dynamic>> rows(String key) => model.rows(key);
  @override
  void initState() {
    super.initState();
    model = createModel();
    model.load();
  }

  @override
  void didUpdateWidget(covariant PaymentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.member.userId != widget.member.userId ||
        oldWidget.member.clinicId != widget.member.clinicId ||
        oldWidget.repository != widget.repository) {
      model.dispose();
      model = createModel();
      filter = 'todos';
      model.load();
    }
  }

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  Future<void> load() => model.load();
  Future<void> report({
    Map<String, dynamic> initial = const {},
    bool aiAssisted = false,
    PreparedOperationalPayment? prepared,
  }) async {
    if (!model.canReport) return;
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RxEntryScreen(
          title: 'Registrar transacción externa',
          fields: [
            const RxField(
              'direction',
              'Movimiento',
              type: 'select',
              options: {
                'ingreso': 'Cobro recibido',
                'egreso': 'Pago realizado',
              },
              required: true,
            ),
            const RxField(
              'method',
              'Medio',
              type: 'select',
              options: {
                'efectivo': 'Efectivo',
                'transferencia': 'Transferencia',
                'tarjeta': 'Tarjeta',
              },
              required: true,
            ),
            const RxField('amount', 'Importe bruto MXN', required: true),
            const RxField(
              'provider',
              'Banco, terminal o plataforma (efectivo: caja)',
              required: true,
            ),
            const RxField(
              'external_reference',
              'Referencia / ID de transacción (obligatoria salvo efectivo)',
            ),
            RxField(
              'sale_id',
              'Venta existente opcional (solo cobros)',
              type: 'select',
              options: {
                for (final s in rows(
                  'sales',
                ).where((s) => s['reversed'] != true))
                  s['id'] as String:
                      '${s['method']} · \$${s['total']} · ${s['id']}',
              },
            ),
            const RxField(
              'occurred_at',
              'Fecha y hora de la transacción',
              type: 'local_instant',
              required: true,
            ),
            const RxField(
              'card_last_four',
              'Últimos 4 dígitos de tarjeta, opcional. Nunca número completo ni CVV',
            ),
            const RxField('notes', 'Nota sin datos bancarios sensibles'),
          ],
          initial: initial,
          reviewText: aiAssisted
              ? 'Borrador generado con IA. Verifica cada dato; no se ejecuta ningún cobro.'
              : 'Registrar una referencia externa no confirma el pago ni ejecuta un cobro.',
          submitLabel: 'Revisar y registrar referencia',
          submit: (d, op) async {
            if (!model.canReport) {
              throw StateError('explicit_permission_required');
            }
            final payload = Map<String, dynamic>.from(
              jsonDecode(jsonEncode(d)) as Map,
            );
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Confirmar referencia financiera'),
                content: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Revisa estos datos. Se registrará una referencia pendiente; no se cobrará ni conciliará ningún pago.',
                      ),
                      const SizedBox(height: 12),
                      SelectableText(jsonEncode(payload)),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Cancelar'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('Confirmar y registrar'),
                  ),
                ],
              ),
            );
            if (confirmed != true) {
              throw const FormatException('Registro cancelado; no se guardó.');
            }
            if (prepared != null) {
              try {
                await model.load();
                if (!model.canReport) {
                  throw StateError('explicit_permission_required');
                }
                final gateway = operationalGateway;
                if (gateway == null) {
                  throw StateError('operational_gateway_required');
                }
                final result = await confirmOperationalPayment(
                  gateway: gateway,
                  prepared: prepared,
                  reviewedPayload: payload,
                  clinicId: widget.member.clinicId,
                  explicitlyConfirmed: confirmed == true,
                );
                if (result['status'] != 'committed') {
                  throw FormatException(
                    result['status'] == 'pending'
                        ? 'El servidor aún no confirma el registro. Revisa el estado antes de reintentar.'
                        : 'No se pudo confirmar la referencia con el servidor.',
                  );
                }
              } catch (e) {
                throw FormatException(
                  e is FormatException ? e.message : paymentError(e),
                );
              }
              return;
            }
            final confirmation = PaymentDraftConfirmation(
              clinicId: widget.member.clinicId,
              actorId: widget.member.userId,
              operationId: op,
              payload: payload,
            );
            try {
              await model.load();
              if (!model.canReport ||
                  !confirmation.matches(
                    clinicId: widget.member.clinicId,
                    actorId: widget.member.userId,
                    operationId: op,
                    payload: payload,
                  )) {
                throw StateError('payment_confirmation_mismatch');
              }
              await executeConfirmedPaymentReference(
                repository: widget.repository,
                confirmation: confirmation,
                clinicId: widget.member.clinicId,
                actorId: widget.member.userId,
                operationId: op,
                payload: payload,
                explicitlyConfirmed: confirmed == true,
              );
            } catch (e) {
              throw FormatException(paymentError(e));
            }
          },
        ),
      ),
    );
    if (ok == true && mounted) await load();
  }

  Future<void> prepareWithAi() async {
    final assistant = widget.ai;
    if (assistant == null || !model.canReport) return;
    final controller = TextEditingController();
    try {
      final request = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Preparar referencia con IA'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 2000,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Datos no sensibles de la transacción',
              helperText: 'No incluyas número completo de tarjeta ni CVV.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: const Text('Continuar'),
            ),
          ],
        ),
      );
      if (!mounted || request == null) return;
      if (operationalGateway != null) {
        final loader = widget.operationalDraft ?? requestOperationalPaymentDraft;
        final prepared = await loader(
          context,
          repository: assistant,
          member: widget.member,
          title: 'Borrador de referencia de pago',
          request: request,
        );
        if (!mounted || prepared == null) return;
        await report(
          initial: prepared.draft.toMap(),
          aiAssisted: true,
          prepared: prepared,
        );
        return;
      }
      final prompt = AiOperationalTools.paymentPrompt(request);
      final output = await requestAiDraft(
        context,
        repository: assistant,
        member: widget.member,
        title: 'Borrador de referencia de pago',
        prompt: prompt,
      );
      if (!mounted || output == null) return;
      final initial = AiOperationalTools.parsePaymentPrefill(
        tool: 'payment.reference.prefill',
        output: output,
      ).toMap();
      await report(initial: initial, aiAssisted: true);
    } catch (e) {
      if (!mounted) return;
      final message = e is FormatException ? e.message : paymentError(e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> reconcile(Map<String, dynamic> t) async {
    if (!model.canReconcile(admin)) return;
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RxEntryScreen(
          title: 'Conciliar contra comprobante / estado de cuenta',
          fields: const [
            RxField(
              'decision',
              'Resultado',
              type: 'select',
              options: {
                'verificada': 'Verificada manualmente',
                'rechazada': 'Rechazada / referencia incorrecta',
              },
              required: true,
            ),
            RxField('fee', 'Comisión de la plataforma MXN', required: true),
            RxField(
              'reason',
              'Referencia de comprobación o motivo (mínimo 5 caracteres)',
              required: true,
            ),
          ],
          submit: (d, op) async {
            try {
              await widget.repository.write('pay_reconcile', {
                'p_id': t['id'],
                'p_decision': d['decision'],
                'p_fee': d['fee'],
                'p_reason': d['reason'],
                'p_operation': op,
              });
            } catch (e) {
              throw FormatException(paymentError(e));
            }
          },
        ),
      ),
    );
    if (ok == true && mounted) await load();
  }

  Future<List<Map<String, dynamic>>> freshTransactions() async {
    final current = model;
    if (current.busy) throw StateError('payment_refresh_required');
    await current.load();
    if (!mounted || current != model || current.error != null) {
      throw StateError('payment_access_required');
    }
    return current.rows('transactions');
  }

  Future<void> export() async {
    try {
      final transactions = await freshTransactions();
      await FilePicker.saveFile(
        fileName: 'transacciones.csv',
        bytes: Uint8List.fromList(
          utf8.encode('\uFEFF${BackupArchive.tableCsv(transactions)}'),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('No se pudo exportar.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('Cobros y pagos')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          BrandedExportAction(
            repository: widget.identity,
            clinicId: widget.member.clinicId,
            clinicName: widget.member.clinicName,
            title: 'Transacciones · Reporte interno · No comprobante fiscal',
            fileName: 'transacciones',
            rows: () async =>
                csvRows(BackupArchive.tableCsv(await freshTransactions())),
          ),
          const Text(
            'Las ventas ya registran efectivo, tarjeta o transferencia. Aquí se añaden referencias externas sin duplicar venta, caja o inventario. Las referencias nuevas quedan pendientes de revisión; no confirman el pago por sí mismas.',
          ),
          const Text(
            'Cobrar desde esta app requiere una pasarela configurada y confirmación de servidor. Esa conexión sigue pendiente.',
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!),
          Wrap(
            spacing: 8,
            children: [
              FilledButton(
                onPressed: model.canReport ? report : null,
                child: const Text('Registrar transacción'),
              ),
              if (widget.ai != null)
                OutlinedButton(
                  onPressed: model.canReport ? prepareWithAi : null,
                  child: const Text('Preparar referencia con IA'),
                ),
              TextButton(
                onPressed: busy ? null : export,
                child: const Text('CSV'),
              ),
              IconButton(
                onPressed: busy ? null : load,
                icon: const Icon(VetIcons.refresh),
              ),
            ],
          ),
          DropdownButton<String>(
            value: filter,
            items: [
              for (final m in ['todos', 'efectivo', 'transferencia', 'tarjeta'])
                DropdownMenuItem(value: m, child: Text(m)),
            ],
            onChanged: (m) => setState(() => filter = m!),
          ),
          for (final t in rows(
            'transactions',
          ).where((t) => filter == 'todos' || t['method'] == filter))
            Card(
              child: ListTile(
                title: Text(
                  '${t['direction']} · ${t['method']} · \$${t['amount']} MXN',
                ),
                subtitle: Text(
                  '${t['provider']} · ${t['external_reference'] ?? 'sin referencia externa'}\n${t['state']} · ${t['occurred_at']}\n${t['net'] == null ? '' : 'Comisión \$${t['fee']} · neto \$${t['net']}'}${t['review_reason'] == null ? '' : '\n${t['review_reason']}'}',
                ),
                trailing: model.canReconcile(admin)
                    ? IconButton(
                        icon: const Icon(VetIcons.clipboardChecks),
                        onPressed: busy ? null : () => reconcile(t),
                      )
                    : null,
              ),
            ),
          const Divider(),
          const Text('Ventas registradas en caja'),
          for (final s in rows('sales'))
            ListTile(
              title: Text('${s['method']} · \$${s['total']} MXN'),
              subtitle: Text(
                '${s['created_at']} · ${s['id']}${s['reversed'] == true ? ' · con reverso' : ''}',
              ),
            ),
        ],
      ),
    ),
  );
}

String paymentError(Object error) {
  final t = error.toString();
  const messages = {
    'payment_external_unique':
        'Esa referencia ya está registrada para esta plataforma en la clínica.',
    'payment_sale_mismatch':
        'El importe o medio no coincide con la venta elegida.',
    'payment_allocation_exceeds_sale':
        'Las referencias verificadas excederían el total de esa venta.',
    'fee_exceeds_payment': 'La comisión supera el importe de la transacción.',
    'reversed_sale': 'La venta tiene un reverso; revisa su conciliación.',
    'own_sale_required': 'La venta no pertenece a tu caja o clínica.',
    'explicit_permission_required':
        'Falta un permiso vigente para esta acción. Actualiza o consulta con la administración.',
    'inventory_read_permission_required':
        'Tu acceso de consulta a inventario dejó de estar vigente.',
    'admin_required': 'Solo admin puede conciliar.',
    'unsupported_payment_fields':
        'El registro incluye campos bancarios no admitidos.',
  };
  for (final e in messages.entries) {
    if (t.contains(e.key)) return e.value;
  }
  return 'No se pudo registrar. Revisa los campos, conexión y permisos.';
}
