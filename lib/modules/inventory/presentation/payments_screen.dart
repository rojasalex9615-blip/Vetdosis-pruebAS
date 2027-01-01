import '../../../vet_ui/clinical_panel.dart';
import '../../../vet_ui/vet_components.dart';
import '../../identity/domain/identity_repository.dart';
import '../../exports/domain/branded_export.dart';
import '../../exports/presentation/branded_export_action.dart';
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
  });
  final InventoryRepository repository;
  final ClinicMembership member;
  final IdentityRepository? identity;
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
  Future<void> report() async {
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
              panel: ('Importe y medio', Icons.payments_outlined),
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
              'Banco, terminal o plataforma',
              panel: ('Referencia externa', Icons.receipt_long_outlined),
              hint: 'Para efectivo, escribe caja.',
              required: true,
            ),
            const RxField(
              'external_reference',
              'Referencia o ID',
              hint: 'Obligatoria salvo en efectivo.',
            ),
            RxField(
              'sale_id',
              'Venta vinculada',
              hint: 'Opcional, solo para cobros.',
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
              'Últimos 4 dígitos (opcional)',
              hint: 'Nunca ingreses el número completo ni el CVV.',
            ),
            const RxField(
              'notes',
              'Nota',
              hint: 'Sin datos bancarios sensibles.',
            ),
          ],
          submit: (d, op) async {
            try {
              await widget.repository.write('pay_report', {
                'p_clinic': widget.member.clinicId,
                'p_data': d,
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
          const ClinicalPanel(
            'Referencias externas',
            Icons.receipt_long_outlined,
            children: [
              Text(
                'Registrar una referencia no duplica la venta ni mueve caja o inventario. Queda pendiente de revisión y por sí sola no confirma el pago.',
              ),
              SizedBox(height: 8),
              Text(
                'Cobrar desde esta app requiere una pasarela configurada y confirmación del servidor. La conexión sigue pendiente.',
              ),
            ],
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!),
          FilledButton.icon(
            icon: const Icon(Icons.add),
            onPressed: model.canReport ? report : null,
            label: const Text('Registrar transacción'),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  value: filter,
                  items: [
                    for (final m in [
                      'todos',
                      'efectivo',
                      'transferencia',
                      'tarjeta',
                    ])
                      DropdownMenuItem(
                        value: m,
                        child: Text(
                          m == 'todos'
                              ? 'Todos los medios'
                              : '${m[0].toUpperCase()}${m.substring(1)}',
                        ),
                      ),
                  ],
                  onChanged: (m) => setState(() => filter = m!),
                ),
              ),
              IconButton(
                tooltip: 'Actualizar referencias',
                onPressed: busy ? null : load,
                icon: const Icon(VetIcons.refresh),
              ),
            ],
          ),
          if (!busy &&
              error == null &&
              !rows(
                'transactions',
              ).any((t) => filter == 'todos' || t['method'] == filter))
            const Text('Sin referencias para este filtro.'),
          for (final t in rows(
            'transactions',
          ).where((t) => filter == 'todos' || t['method'] == filter))
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: VetCard(
                padding: const EdgeInsets.all(8),
                child: ListTile(
                  title: Text(
                    '${t['direction']} · ${t['method']} · \$${t['amount']} MXN',
                  ),
                  subtitle: Text(
                    '${t['provider']} · ${t['external_reference'] ?? 'sin referencia externa'}\n${t['state']} · ${t['occurred_at']}\n${t['net'] == null ? '' : 'Comisión \$${t['fee']} · neto \$${t['net']}'}${t['review_reason'] == null ? '' : '\n${t['review_reason']}'}',
                  ),
                  trailing: model.canReconcile(admin)
                      ? IconButton(
                          tooltip: 'Revisar referencia',
                          icon: const Icon(VetIcons.clipboardChecks),
                          onPressed: busy ? null : () => reconcile(t),
                        )
                      : null,
                ),
              ),
            ),
          const Divider(),
          const VetSectionHeader(title: 'Ventas registradas en caja'),
          for (final s in rows('sales'))
            ListTile(
              title: Text('${s['method']} · \$${s['total']} MXN'),
              subtitle: Text(
                '${s['created_at']} · ${s['id']}${s['reversed'] == true ? ' · con reverso' : ''}',
              ),
            ),
          if (!busy && error == null && rows('sales').isEmpty)
            const Text('Sin ventas en esta consulta.'),
          const SizedBox(height: 20),
          const VetSectionHeader(title: 'Exportar transacciones'),
          TextButton(onPressed: busy ? null : export, child: const Text('CSV')),
          BrandedExportAction(
            repository: widget.identity,
            clinicId: widget.member.clinicId,
            clinicName: widget.member.clinicName,
            title: 'Transacciones · Reporte interno · No comprobante fiscal',
            fileName: 'transacciones',
            rows: () async =>
                csvRows(BackupArchive.tableCsv(await freshTransactions())),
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
