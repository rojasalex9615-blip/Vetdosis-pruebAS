import '../../core/widgets/app_heading_scope.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../auth/domain/clinic_membership.dart';
import '../patients/presentation/patient_view_model.dart' show newOperationId;
import '../backup/domain/backup_archive.dart';
import 'clinic_register_repository.dart';
import 'clinic_register_error.dart';
import '../../vet_ui/vet_components.dart';
import '../../vet_ui/vet_theme.dart';
import '../../vet_ui/vet_icons.dart';
import '../offline/data/clinical_draft_store.dart';

class ClinicRegisterScreen extends StatefulWidget {
  const ClinicRegisterScreen({
    super.key,
    required this.repository,
    required this.member,
    required this.kind,
    required this.isCurrent,
    this.pendingStore,
  });
  final ClinicRegisterRepository repository;
  final ClinicMembership member;
  final ClinicRegisterKind kind;
  final bool Function() isCurrent;
  final ClinicalDraftStore? pendingStore;

  @override
  State<ClinicRegisterScreen> createState() => _ClinicRegisterScreenState();
}

class _ClinicRegisterScreenState extends State<ClinicRegisterScreen> {
  final form = GlobalKey<FormState>();
  late final fields = <String, TextEditingController>{
    for (final key in labels.keys) key: TextEditingController(),
  };
  List<Map<String, dynamic>> records = [];
  bool loading = false, saving = false, canWrite = false, canApprove = false;
  bool hasMore = false, reviewed = false;
  String status = '', stage = 'generation', quantityStatus = 'unknown';
  String protocolStatus = 'draft';
  String? previous;
  String operation = newOperationId();
  Map<String, String>? pending;
  int revision = 0;

  bool pendingLoaded = false;
  bool readAllowed = false;
  bool recoveryFailed = false;
  bool uncertain = false;
  List<String> get pendingScope => [
    widget.member.userId,
    widget.member.clinicId,
    'clinic-register',
    widget.kind.code,
    'pending',
  ];

  bool get rpbi => widget.kind == ClinicRegisterKind.rpbi;
  Map<String, String> get labels => rpbi
      ? const {
          'title': 'Identificación del lote',
          'waste_type': 'Tipo de residuo según el criterio de la clínica',
          'quantity': 'Cantidad',
          'unit': 'Unidad',
          'observed_at': 'Fecha y hora observada (ISO 8601)',
          'area': 'Área de generación o almacenamiento',
          'provider': 'Proveedor o responsable de recolección',
          'proof_reference': 'Referencia del comprobante',
          'notes': 'Observaciones',
          'reason': 'Motivo del movimiento o corrección',
        }
      : const {
          'title': 'Nombre del protocolo',
          'document_reference': 'Fuente o documento de la clínica',
          'version': 'Versión',
          'applicability': 'Ámbito, especie y condiciones de aplicación',
          'steps': 'Pasos e indicaciones revisables',
          'reason': 'Motivo de la nueva versión o cambio de estado',
        };

  @override
  void initState() {
    super.initState();
    if (rpbi) {
      fields['observed_at']!.text = DateTime.now().toUtc().toIso8601String();
    }
    load();
  }

  @override
  void dispose() {
    revision++;
    for (final field in fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> load({bool more = false}) async {
    final current = ++revision;
    if (!widget.isCurrent()) return;
    setState(() => loading = true);
    try {
      final page = await widget.repository.list(
        widget.member.clinicId,
        widget.kind,
        more ? records.length : 0,
      );
      if (!mounted || current != revision) return;
      if (!widget.isCurrent()) throw StateError('Context changed');
      recoveryFailed = false;
      try {
        if (!pendingLoaded && widget.pendingStore != null) {
          final saved = await widget.pendingStore!.load(pendingScope);
          if (!mounted || current != revision || !widget.isCurrent()) return;
          if (saved != null) {
            pending = Map<String, String>.from(saved['data'] as Map);
            previous = saved['previous'] as String?;
            operation = saved['operation'] as String;
            for (final field in fields.entries) {
              field.value.text = pending![field.key] ?? '';
            }
            stage = pending!['stage'] ?? 'generation';
            quantityStatus = pending!['quantity_status'] ?? 'unknown';
            protocolStatus = pending!['status'] ?? 'draft';
            reviewed = pending!['reviewed'] == 'true';
            uncertain = saved['attempted'] == true;
          }
          pendingLoaded = true;
        }
      } catch (_) {
        if (!mounted || current != revision || !widget.isCurrent()) return;
        recoveryFailed = true;
      }
      setState(() {
        records = more ? [...records, ...page.records] : page.records;
        canWrite = page.canWrite && !recoveryFailed;
        canApprove = page.canApprove && !recoveryFailed;
        hasMore = page.hasMore;
        readAllowed = true;
        status = recoveryFailed
            ? 'El historial se cargó. No se pudo recuperar el guardado pendiente cifrado.'
            : records.isEmpty
            ? 'No hay registros en esta clínica.'
            : '';
      });
    } catch (error) {
      if (mounted && current == revision) {
        setState(() {
          records = [];
          canWrite = false;
          readAllowed = false;
          canApprove = false;
          status = clinicRegisterReadError(error, widget.kind);
        });
      }
    } finally {
      if (mounted && current == revision) setState(() => loading = false);
    }
  }

  void select(
    Map<String, dynamic>? row, {
    bool approve = false,
    bool retire = false,
  }) {
    if (pending != null || saving) return;
    final data = Map<String, dynamic>.from(row?['data'] as Map? ?? {});
    setState(() {
      previous = row?['id'] as String?;
      for (final entry in fields.entries) {
        entry.value.text = data[entry.key]?.toString() ?? '';
      }
      fields['reason']!.clear();
      stage = data['stage'] as String? ?? 'generation';
      quantityStatus = data['quantity_status'] as String? ?? 'unknown';
      protocolStatus = approve
          ? 'approved'
          : retire
          ? 'retired'
          : 'draft';
      reviewed = false;
      if (rpbi && row == null) {
        fields['observed_at']!.text = DateTime.now().toUtc().toIso8601String();
      }
      operation = newOperationId();
    });
  }

  Future<void> save() async {
    if (saving || loading || !widget.isCurrent()) return;
    if (pending == null) {
      if (!(form.currentState?.validate() ?? false)) return;
      if (protocolStatus == 'approved' && !reviewed) return;
      if (rpbi &&
          ['storage', 'collection'].contains(stage) &&
          previous == null) {
        setState(
          () => status =
              'Selecciona el lote desde el historial para añadir este movimiento.',
        );
        return;
      }
      final data = <String, String>{
        for (final entry in fields.entries)
          if (entry.value.text.trim().isNotEmpty)
            entry.key: entry.value.text.trim(),
      };
      if (rpbi) {
        data['stage'] = stage;
        data['quantity_status'] = quantityStatus;
        if (quantityStatus == 'unknown') {
          data.remove('quantity');
          data.remove('unit');
        }
        data['observed_at'] = DateTime.parse(
          data['observed_at']!,
        ).toUtc().toIso8601String();
      } else {
        data['status'] = protocolStatus;
        if (protocolStatus == 'approved') data['reviewed'] = 'true';
      }
      pending = Map.unmodifiable(data);
    }
    setState(() => saving = true);
    var sent = false;
    try {
      await widget.pendingStore?.save(pendingScope, {
        'data': pending,
        'previous': previous,
        'operation': operation,
        'attempted': true,
      });
      if (!mounted || !widget.isCurrent()) return;
      sent = true;
      await widget.repository.append(
        widget.member.clinicId,
        widget.kind,
        pending!,
        previous,
        operation,
      );
      if (!mounted || !widget.isCurrent()) return;
      await widget.pendingStore?.remove(pendingScope);
      if (!mounted || !widget.isCurrent()) return;
      pending = null;
      uncertain = false;
      saving = false;
      select(null);
      await load();
      if (mounted) {
        setState(
          () => status = records.isEmpty && !canWrite
              ? 'Guardado confirmado. No se pudo actualizar la consulta.'
              : 'Guardado confirmado.',
        );
      }
    } catch (error) {
      final rejected =
          !uncertain &&
          error is PostgrestException &&
          (error.code == 'P0001' ||
              error.code?.startsWith('22') == true ||
              error.code?.startsWith('23') == true);
      if (rejected) {
        try {
          await widget.pendingStore?.remove(pendingScope);
          pending = null;
          operation = newOperationId();
        } catch (_) {
          uncertain = true;
        }
      } else {
        uncertain = uncertain || sent;
      }
      if (mounted) {
        setState(
          () => status = pending == null
              ? 'El servidor rechazó el registro. Revisa los datos y permisos antes de volver a guardarlo.'
              : 'Guardado sin confirmación. Reintenta con los mismos datos antes de iniciar otro registro.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> export() async {
    if (!readAllowed || records.isEmpty) return;
    var historyLoaded = false;
    try {
      if (!widget.isCurrent()) return;
      final rows = <Map<String, dynamic>>[];
      var offset = 0;
      while (true) {
        final page = await widget.repository.list(
          widget.member.clinicId,
          widget.kind,
          offset,
        );
        if (!mounted || !widget.isCurrent()) return;
        rows.addAll(page.records);
        if (!page.hasMore) break;
        if (page.records.isEmpty) throw StateError('Invalid page');
        offset += page.records.length;
      }
      historyLoaded = true;
      final csv = BackupArchive.tableCsv([
        for (final row in rows)
          {
            'id': row['id'],
            'previous_id': row['previous_id'],
            'actor_id': row['actor_id'],
            'recorded_at': row['recorded_at'],
            'superseded': row['superseded'],
            ...Map<String, dynamic>.from(row['data'] as Map),
          },
      ]);
      if (!mounted || !widget.isCurrent()) return;
      final saved = await FilePicker.saveFile(
        fileName: '${widget.kind.code}-historial.csv',
        bytes: Uint8List.fromList(utf8.encode('\uFEFF$csv')),
      );
      if (mounted && widget.isCurrent()) {
        setState(
          () => status = kIsWeb
              ? 'Descarga del CSV iniciada.'
              : saved == null
              ? 'Exportación cancelada.'
              : 'Archivo CSV guardado.',
        );
      }
    } catch (error) {
      if (mounted && widget.isCurrent()) {
        setState(() {
          if (!historyLoaded) {
            readAllowed = false;
            canWrite = false;
            canApprove = false;
            records = [];
          }
          status = historyLoaded
              ? 'El historial se consultó, pero no se pudo guardar el CSV en este dispositivo.'
              : clinicRegisterReadError(error, widget.kind);
        });
      }
    }
  }

  String? validate(String key, String? input) {
    final value = input?.trim() ?? '';
    if (value.length > 10000) return 'Máximo 10000 caracteres.';
    final required = rpbi
        ? [
            'title',
            'waste_type',
            'observed_at',
            'area',
            if (quantityStatus != 'unknown') ...['quantity', 'unit'],
            if (stage == 'collection') ...['provider', 'proof_reference'],
          ]
        : ['title', 'document_reference', 'version', 'applicability', 'steps'];
    if ((required.contains(key) || key == 'reason' && previous != null) &&
        value.isEmpty) {
      return 'Completa este campo.';
    }
    if (key == 'observed_at') {
      final time = DateTime.tryParse(value);
      if (time == null || time.isAfter(DateTime.now())) {
        return 'Indica una fecha y hora observada válida.';
      }
    }
    if (key == 'quantity' &&
        quantityStatus != 'unknown' &&
        !RegExp(r'^\d{1,12}(\.\d{1,6})?$').hasMatch(value)) {
      return 'Usa un decimal exacto, con punto y hasta seis decimales.';
    }
    return null;
  }

  String _statusLabel(Object? value) => switch (value) {
    'draft' => 'Borrador',
    'approved' => 'Aprobado',
    'retired' => 'Retirado',
    _ => value.toString(),
  };

  @override
  Widget build(BuildContext context) {
    if (!widget.isCurrent()) {
      return const Text('Vuelve a abrir el módulo con tu cuenta y clínica.');
    }
    final locked = saving || loading || pending != null;
    final approval =
        protocolStatus == 'approved' || protocolStatus == 'retired';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        VetCard(
          accent: VetColors.brandAqua,
          glassPanel: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!AppHeadingScope.owns(context, {widget.kind.title}))
              VetSectionHeader(
                title: widget.kind.title,
                icon: rpbi ? VetIcons.clipboardList : VetIcons.documentCheck,
                bareIcon: !rpbi,
                accent: rpbi ? null : VetColors.violet,
              ),
            Text(rpbi
                ? 'Registra criterios y movimientos propios de la clínica, con sus comprobantes.'
                : 'Cada versión conserva su fuente y responsable de revisión.'),
          ]),
        ),
        const SizedBox(height: 10),
        if (status.isNotEmpty) VetNotice(text: status, icon: VetIcons.info,
          kind: readAllowed ? VetBadgeKind.information : VetBadgeKind.warning),
        if (loading) const LinearProgressIndicator(),
        Wrap(
          spacing: 8,
          children: [
            TextButton.icon(
              icon: const Icon(VetIcons.refresh, size: 17),
              onPressed: loading || saving ? null : () => load(),
              label: const Text('Actualizar'),
            ),
            TextButton.icon(
              icon: const Icon(Icons.file_download_outlined, size: 18),
              onPressed: loading || saving || !readAllowed || records.isEmpty
                  ? null
                  : export,
              label: const Text('Exportar historial CSV'),
            ),
          ],
        ),
        if (canWrite || pending != null)
          Form(
            key: form,
            child: Column(
              children: [
                if (previous != null)
                  Text('Versión o movimiento vinculado a $previous'),
                if (rpbi) ...[
                  DropdownButtonFormField<String>(
                    initialValue: stage,
                    key: ValueKey('stage-$previous-$stage'),
                    decoration: const InputDecoration(labelText: 'Movimiento'),
                    items: const [
                      DropdownMenuItem(
                        value: 'generation',
                        child: Text('Generación'),
                      ),
                      DropdownMenuItem(
                        value: 'storage',
                        child: Text('Almacenamiento'),
                      ),
                      DropdownMenuItem(
                        value: 'collection',
                        child: Text('Recolección'),
                      ),
                      DropdownMenuItem(
                        value: 'incident',
                        child: Text('Incidencia'),
                      ),
                    ],
                    onChanged: locked
                        ? null
                        : (value) => setState(() => stage = value!),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: quantityStatus,
                    key: ValueKey('quantity-$previous-$quantityStatus'),
                    decoration: const InputDecoration(
                      labelText: 'Estado de la cantidad',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'measured',
                        child: Text('Medida'),
                      ),
                      DropdownMenuItem(
                        value: 'estimated',
                        child: Text('Estimada'),
                      ),
                      DropdownMenuItem(
                        value: 'unknown',
                        child: Text('Desconocida'),
                      ),
                    ],
                    onChanged: locked
                        ? null
                        : (value) => setState(() => quantityStatus = value!),
                  ),
                ] else
                  Text(switch (protocolStatus) {
                    'approved' => 'Revisión de la versión exacta',
                    'retired' => 'Retiro de la versión',
                    _ => 'Borrador de protocolo',
                  }),
                for (final entry in fields.entries)
                  if (!(rpbi &&
                      quantityStatus == 'unknown' &&
                      ['quantity', 'unit'].contains(entry.key)))
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: TextFormField(
                        controller: entry.value,
                        readOnly: locked || approval && entry.key != 'reason',
                        maxLines: ['notes', 'steps'].contains(entry.key)
                            ? 4
                            : 1,
                        decoration: InputDecoration(
                          labelText: labels[entry.key],
                          floatingLabelBehavior: const {'quantity', 'unit', 'observed_at'}.contains(entry.key)
                              ? FloatingLabelBehavior.always
                              : FloatingLabelBehavior.auto,
                          hintText: switch (entry.key) {
                            'title' => rpbi ? 'Ej. Lote 01' : 'Ej. Limpieza de consultorios',
                            'document_reference' => 'Título o enlace del documento',
                            'version' => 'Ej. 1.0',
                            'applicability' => 'Indica a quién y cuándo aplica',
                            'steps' => 'Describe los pasos en orden',
                            'reason' => 'Explica el motivo del cambio',
                            'area' => 'Ej. Sala de procedimientos',
                            'proof_reference' => 'Folio o referencia',
                            'quantity' => 'Usa punto para los decimales',
                            _ => null,
                          },
                        ),
                        validator: (value) => validate(entry.key, value),
                      ),
                    ),
                if (protocolStatus == 'approved')
                  CheckboxListTile(
                    title: const Text(
                      'Revisé esta versión exacta y su fuente para el ámbito indicado',
                    ),
                    value: reviewed,
                    onChanged: locked
                        ? null
                        : (value) => setState(() => reviewed = value!),
                  ),
                FilledButton(
                  onPressed: saving || loading ? null : save,
                  child: Text(
                    pending != null
                        ? 'Reintentar guardado'
                        : 'Guardar registro',
                  ),
                ),
                TextButton(
                  onPressed: locked ? null : () => select(null),
                  child: const Text('Nuevo registro'),
                ),
              ],
            ),
          ),
        for (final row in records)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: VetCard(
              accent: VetColors.brandSky,
              glassPanel: true,
              padding: EdgeInsets.zero,
              child: ExpansionTile(
            title: Text((row['data'] as Map)['title'].toString()),
            subtitle: Text(
              '${_statusLabel((row['data'] as Map)['status'] ?? (row['data'] as Map)['stage'])} · ${row['recorded_at']}${row['superseded'] == true ? ' · Historial' : ''}',
            ),
            children: [
              for (final entry in (row['data'] as Map).entries)
                ListTile(
                  title: Text(labels[entry.key] ?? entry.key.toString()),
                  subtitle: Text(entry.key == 'status' ? _statusLabel(entry.value) : entry.value.toString()),
                ),
              Text('Responsable · ${row['actor_id']}'),
              if (canWrite && row['superseded'] != true)
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: locked ? null : () => select(row),
                      child: Text(
                        rpbi
                            ? 'Añadir movimiento o corrección'
                            : 'Nueva versión',
                      ),
                    ),
                    if (!rpbi &&
                        canApprove &&
                        (row['data'] as Map)['status'] == 'draft')
                      TextButton(
                        onPressed: locked
                            ? null
                            : () => select(row, approve: true),
                        child: const Text('Revisar y aprobar'),
                      ),
                    if (!rpbi && (row['data'] as Map)['status'] != 'retired')
                      TextButton(
                        onPressed: locked
                            ? null
                            : () => select(row, retire: true),
                        child: const Text('Retirar versión'),
                      ),
                  ],
                ),
            ],
          ),
            ),
          ),
        if (hasMore)
          TextButton(
            onPressed: loading ? null : () => load(more: true),
            child: const Text('Cargar más'),
          ),
      ],
    );
  }
}
