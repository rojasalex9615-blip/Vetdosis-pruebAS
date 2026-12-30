import '../../offline/data/clinical_draft_store.dart';
import '../../offline/data/local_database.dart';
import '../../prescribing/domain/prescribing_repository.dart';
import '../../prescribing/presentation/prescribing_screen.dart';
import '../../calculations/data/reference_library_repository.dart';
import '../../calculations/presentation/calculation_screen.dart';
import '../../calculations/presentation/reference_library_screen.dart';
import '../../doses/presentation/dose_screen.dart';
import '../../doses/data/personal_dose_repository.dart';
import '../../patients/domain/recorded_weight.dart';
import 'package:flutter/material.dart';
import '../../anesthesia/presentation/anesthesia_screen.dart';
import '../../anesthesia/domain/anesthesia_record.dart';
import '../../emergency/domain/emergency_case_context.dart';
import '../../emergency/data/emergency_repository.dart';
import '../../emergency/presentation/emergency_workspace.dart';
import '../../auth/domain/clinic_membership.dart';
import '../../patients/presentation/patient_view_model.dart'
    show newOperationId;
import '../domain/form_repository.dart';
import '../../prescribing/presentation/rx_entry_screen.dart';
import '../presentation/form_pdf_screen.dart';
import 'clinical_models.dart';
import 'clinical_repository.dart';
import 'clinical_view_model.dart';
import 'clinical_vitals_screen.dart';
import 'vitals_models.dart';
import 'rapid_tests/rapid_test_repository.dart';
import 'rapid_tests/rapid_test_screen.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_theme.dart';

enum ClinicalEntryTarget { cases, emergency, anesthesia }

class ClinicalScreen extends StatefulWidget {
  const ClinicalScreen({
    super.key,
    required this.repository,
    required this.forms,
    required this.member,
    this.patientId,
    this.prescribing,
    this.referenceLibrary,
    this.personalDoses,
    this.initialTarget = ClinicalEntryTarget.cases,
  });
  final ClinicalRepository repository;
  final FormRepository forms;
  final ClinicMembership member;
  final String? patientId;
  final ClinicalEntryTarget initialTarget;
  final PrescribingRepository? prescribing;
  final ReferenceLibraryRepository? referenceLibrary;
  final PersonalDoseRepository? personalDoses;
  @override
  State<ClinicalScreen> createState() => _ClinicalScreenState();
}

class _ClinicalScreenState extends State<ClinicalScreen> {
  late final model = ClinicalViewModel(
    widget.repository,
    widget.member.clinicId,
    widget.patientId,
  );
  @override
  void initState() {
    super.initState();
    model.load();
  }

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  void message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> original(
    ClinicalCase c, {
    String? documentId,
    String? title,
  }) async {
    try {
      final id = documentId ?? c.documentId;
      if (id == null) {
        message('Este caso todavía no tiene un documento firmado.');
        return;
      }
      final pdf = await widget.forms.pdf(id);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => FormPdfScreen(
            pdf: pdf,
            title: title ?? 'Documento clínico original',
            signed: true,
          ),
        ),
      );
    } catch (_) {
      message('No se pudo abrir el PDF original.');
    }
  }

  bool registering = false;
  Future<void> registerCase() async {
    if (registering || model.busy) {
      return;
    }
    registering = true;
    try {
      await model.load();
      if (!mounted || !model.canCreate) {
        return;
      }
      final source = widget.repository as ClinicalCaseRegistrationRepository;
      String? created;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => RxEntryScreen(
            title: 'Registrar caso',
            reviewText:
                'Registra el contexto inicial. Elegir al MVZ no acredita que atendió ni autoriza procedimientos. No se crea PDF ni se rellenan mediciones o SOAP.',
            fields: [
              RxField(
                'patient_id',
                'Paciente',
                type: 'select',
                options: {
                  for (final r
                      in model
                          .rows('patients')
                          .where(
                            (r) =>
                                widget.patientId == null ||
                                r['id'] == widget.patientId,
                          ))
                    r['id'] as String: r['name'] as String,
                },
                required: true,
              ),
              RxField(
                'responsible_id',
                'MVZ responsable seleccionado',
                type: 'select',
                options: {
                  for (final r in model.rows('responsibles'))
                    r['id'] as String: '${r['name']} · ${r['license']}',
                },
                required: true,
              ),
              const RxField(
                'kind',
                'Contexto del caso (no acredita realización)',
                type: 'select',
                options: {
                  'clinical_history': 'Atención clínica',
                  'surgical_sheet': 'Cirugía',
                  'surgical_risk': 'Evaluación prequirúrgica',
                },
                required: true,
              ),
              const RxField(
                'clinical_date',
                'Fecha clínica',
                type: 'local_date',
                required: true,
              ),
              const RxField('reason', 'Motivo de atención', required: true),
              const RxField('notes', 'Notas iniciales (opcional)'),
            ],
            submit: (data, operation) async {
              created = await source.registerCase(
                widget.member.clinicId,
                data,
                operation,
              );
            },
          ),
        ),
      );
      if (mounted) {
        await model.load(caseId: created);
      }
    } finally {
      registering = false;
    }
  }

  Future<void> append(String mode, {Map<String, dynamic>? correction}) async {
    final c = model.selected!.caseData;
    if (model.permissionsKnown) {
      await appendPermitted(mode, correction: correction);
      return;
    }
    try {
      final staff = await widget.forms.staff(widget.member.clinicId);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ClinicalEntryScreen(
            repository: widget.repository,
            member: widget.member,
            caseData: c,
            mode: mode,
            staff: staff,
            correction: correction,
          ),
        ),
      );
      if (mounted) await model.load(caseId: c.id);
    } catch (_) {
      message('No se pudo abrir la captura.');
    }
  }

  Future<void> appendPermitted(
    String mode, {
    Map<String, dynamic>? correction,
  }) async {
    final c = model.selected!.caseData;
    await model.load(caseId: c.id);
    if (!mounted) {
      return;
    }
    final capability = mode == 'observation'
        ? (correction == null ? 'observe' : 'correct')
        : mode == 'grant'
        ? 'authorize'
        : mode == 'bind'
        ? 'bind'
        : 'act';
    if (!model.can(capability)) {
      message('La autorización cambió. Actualiza antes de continuar.');
      return;
    }
    final observation = mode == 'observation',
        grant = mode == 'grant',
        binding = mode == 'bind';
    final members = {
      for (final r in model.rows('members'))
        r['id'] as String: r['label'] as String,
    };
    final mapped = {
      for (final r in model.rows('bindings'))
        r['scope'] as String: clinicalScopes[r['scope']]!,
    };
    final fields = <RxField>[
      if (observation && correction == null)
        RxField(
          'kind',
          'Medición que realizaste',
          type: 'select',
          options: {
            for (final e in observationNames.entries)
              e.key: '${e.value} (${observationUnits[e.key]})',
          },
          required: true,
        ),
      if (observation)
        RxField(
          'value',
          correction == null
              ? 'Valor (unidad indicada por la medición)'
              : 'Nuevo valor (${correction['unit']})',
          required: true,
        ),
      if (!observation)
        RxField(
          'scope',
          'Procedimiento',
          type: 'select',
          options: binding
              ? clinicalScopes
              : grant
              ? mapped
              : {
                  for (final scope in model.actScopes)
                    scope: clinicalScopes[scope]!,
                },
          required: true,
        ),
      if (grant)
        RxField(
          'person',
          'Persona autorizada para este caso',
          type: 'select',
          options: members,
          required: true,
        ),
      if (binding) ...[
        RxField(
          'procedure',
          'Tipo de procedimiento configurado',
          type: 'select',
          options: {
            for (final r in model.rows('procedures'))
              r['id'] as String: r['name'] as String,
          },
          required: true,
        ),
        const RxField(
          'professional',
          'Habilitación profesional requerida',
          type: 'select',
          options: {'true': 'Sí', 'false': 'No (solo mediciones)'},
          required: true,
        ),
        const RxField(
          'source',
          'Fuente de esta política de la clínica',
          required: true,
        ),
        const RxField(
          'reason',
          'Motivo de la configuración o cambio',
          required: true,
        ),
      ] else ...[
        RxField(
          'at',
          grant
              ? 'Vigente hasta'
              : 'Fecha y hora reales de tu medición o actuación',
          type: 'local_instant',
          required: true,
        ),
        if (!grant)
          RxField(
            'notes',
            observation
                ? 'Observaciones (opcional)'
                : 'Actuación que realizaste y hallazgos',
            required: !observation,
          ),
      ],
      if (correction != null)
        const RxField('reason', 'Motivo de la corrección', required: true),
    ];
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => RxEntryScreen(
          title: binding
              ? 'Configurar procedimiento'
              : grant
              ? 'Autorizar en este caso'
              : observation
              ? 'Anexar mi medición'
              : 'Anexar mi actuación',
          fields: fields,
          reviewText: binding
              ? 'Esta configuración no habilita personas ni concede permisos operativos. Cirugía, anestesia y evaluación conservan la política profesional vigente.'
              : grant
              ? 'Esta autorización se limita al caso y no concede habilitación profesional, permisos operativos, recetas ni controlados.'
              : 'Se registra tu cuenta como quien realizó la entrada. Los campos no capturados permanecen vacíos; no se interpretan como normales.',
          submit: (data, operation) async {
            if (binding) {
              await (widget.repository as ClinicalPermissionRepository)
                  .bindScope(
                    c.id,
                    data['scope'],
                    data['procedure'],
                    data['professional'] == 'true',
                    data['source'],
                    data['reason'],
                  );
            } else if (grant) {
              await widget.repository.authorize(
                c.id,
                data['person'],
                data['scope'],
                data['at'],
                operation,
              );
            } else if (observation) {
              final kind = correction?['kind'] ?? data['kind'];
              await widget.repository.observation(
                c.id,
                validateObservation({
                  'kind': kind,
                  'value': data['value'],
                  'unit': observationUnits[kind],
                  'observed_at': data['at'],
                  'performed_by': widget.member.userId,
                  'notes': data['notes'] ?? '',
                  if (correction != null) 'replaces_id': correction['id'],
                  if (correction != null) 'correction_reason': data['reason'],
                }),
                operation,
              );
            } else {
              await widget.repository.act(
                c.id,
                data['scope'],
                data['notes'],
                widget.member.userId,
                data['at'],
                operation,
              );
            }
          },
        ),
      ),
    );
    if (mounted) {
      await model.load(caseId: c.id);
    }
  }

  String? latestWeight(ClinicalBundle bundle) {
    for (final row in bundle.observations.reversed) {
      if (row['kind'] == 'weight' && row['value'] != null) {
        return row['value'].toString();
      }
    }
    return null;
  }

  /// Re-read the explicit permission contract and exact case before using weight.
  Future<RecordedPatientWeight?> anesthesiaWeight(ClinicalCase clinicalCase) async {
    final clinic = widget.member.clinicId;
    final user = widget.member.userId;
    final gate = ClinicalViewModel(widget.repository, clinic, clinicalCase.patientId);
    try {
      await gate.load(caseId: clinicalCase.id);
      final detail = gate.selected;
      if (!mounted ||
          widget.member.clinicId != clinic ||
          widget.member.userId != user ||
          !gate.permissionsKnown ||
          gate.workspace?['can_read'] != true ||
          gate.error != null ||
          detail == null ||
          !gate.cases.any((c) => c.id == clinicalCase.id &&
              c.patientId == clinicalCase.patientId &&
              c.data['clinic_id'] == clinic)) {
        throw StateError('clinical_weight_access_denied');
      }
      final weights = recordedWeightsFromBundle(
        detail,
        clinicId: clinic,
        patientId: clinicalCase.patientId,
        caseId: clinicalCase.id,
        now: DateTime.now(),
      );
      return weights.isEmpty ? null : weights.first;
    } finally {
      gate.dispose();
    }
  }

  Future<void> openEmergency() async {
    final selected = model.selected?.caseData;
    if (selected == null || selected.patientSpecies.trim().isEmpty) {
      message('Selecciona un expediente con especie registrada.');
      return;
    }
    final original = EmergencyCaseContext(
      clinicId: widget.member.clinicId, patientId: selected.patientId,
      caseId: selected.id, userId: widget.member.userId,
      species: selected.patientSpecies,
    );
    await model.load(caseId: original.caseId);
    if (!mounted) return;
    final current = model.selected?.caseData;
    if (current == null || current.patientSpecies.trim().isEmpty ||
        !model.permissionsKnown || model.workspace?['can_read'] != true ||
        !model.can('act') || !model.actScopes.contains('evaluacion') ||
        !model.actScopes.contains('cuidados') ||
        !original.matches(EmergencyCaseContext(
          clinicId: widget.member.clinicId, patientId: current.patientId,
          caseId: current.id, userId: widget.member.userId,
          species: current.patientSpecies,
        ))) {
      message('No se pudo verificar el acceso y contexto clínico de Urgencias.');
      return;
    }
    final source = widget.repository;
    if (source is! SupabaseClinicalRepository) {
      message('Repositorio de Urgencias no disponible.');
      return;
    }
    final repository = EmergencyRepository(source.client);
    try {
      final rows = <Map<String, dynamic>>[];
      for (var offset = 0;; offset += 50) {
        final page = await repository.events(original.caseId, offset: offset);
        rows.addAll(page);
        if (page.length < 50) break;
      }
      if (!mounted) return;
      final draftStore = ClinicalDraftStore(await openOfflineDatabase());
      final draftScope = [original.userId, original.clinicId,
        original.patientId, original.caseId, 'rcp-pending'];
      Map<String, Object?>? recovered;
      try {
        recovered = await draftStore.load(draftScope);
      } catch (_) {
        if (mounted) message('Recuperación local cifrada no disponible en este dispositivo.');
      }
      if (!mounted) return;
      final episodes = rows.map((r) => r['episode_id'] as String).toSet().toList();
      final choice = recovered != null && (recovered['events'] as List).isNotEmpty
          ? recovered['episode_id'] as String
          : await showDialog<String>(context: context, builder: (context) =>
        SimpleDialog(title: const Text('Episodios de urgencias'), children: [
          if (recovered != null && ((recovered['events'] as List).isNotEmpty ||
          (recovered['clock_microseconds'] as int? ?? 0) > 0))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, recovered!['episode_id'] as String),
              child: const Text('Recuperar episodio con pendientes locales')),
          SimpleDialogOption(onPressed: () => Navigator.pop(context, 'new'),
            child: const Text('Nuevo episodio')),
          for (final id in episodes)
            SimpleDialogOption(onPressed: () => Navigator.pop(context, id),
              child: Text('Episodio · ${rows.firstWhere((r) => r['episode_id'] == id)['observed_at']}')),
        ]));
      if (!mounted || choice == null) return;
      final hex = newOperationId();
      final episode = choice == 'new'
          ? '${hex.substring(0,8)}-${hex.substring(8,12)}-4${hex.substring(13,16)}-8${hex.substring(17,20)}-${hex.substring(20,32)}'
          : choice;
      final operations = Map<Map<String, Object>, String>.identity();
      final times = Map<Map<String, Object>, DateTime>.identity();
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) =>
        EmergencyWorkspace(patientName: current.patientName,
          draftStore: draftStore, draftScope: draftScope, episodeId: episode,
          species: current.patientSpecies,
          history: rows.where((r) => r['episode_id'] == episode).toList(),
          openTool: (workspace, id) async {
            if (id == 'fisiologia' || id == 'laboratorio') {
              final library = widget.referenceLibrary;
              if (library == null) {
                message('Biblioteca no disponible.');
                return;
              }
              Navigator.of(workspace).push<void>(MaterialPageRoute(builder: (_) =>
                ReferenceLibraryScreen(repository: library,
                  clinicId: widget.member.clinicId, initialSection: id,
                  initialSearch: original.species)));
              return;
            }
            if (id == 'dose') {
              if (!model.can('act')) {
                message('Abre un procedimiento editable para usar el peso clínico actual.');
                return;
              }
              try {
                final clinic = widget.member.clinicId;
                final user = widget.member.userId;
                final weight = await anesthesiaWeight(current);
                if (!mounted || !workspace.mounted) return;
                if (weight == null) {
                  message('Registra primero un peso en las mediciones del caso.');
                  return;
                }
                Navigator.of(workspace).push<void>(MaterialPageRoute(builder: (_) =>
                  Scaffold(appBar: AppBar(title: const Text('Dosis y peso registrado')),
                    body: SingleChildScrollView(padding: const EdgeInsets.all(16),
                      child: DoseScreen(clinicId: widget.member.clinicId,
                        userId: widget.member.userId, recordedWeight: weight,
                        personalRepository: widget.personalDoses,
                        admin: widget.member.role == ClinicRole.admin,
                        validateRecordedWeight: (original) async {
                          if (!mounted || widget.member.clinicId != clinic ||
                              widget.member.userId != user) {
                            return false;
                          }
                          final refreshedWeight = await anesthesiaWeight(current);
                          return mounted && widget.member.clinicId == clinic &&
                              widget.member.userId == user &&
                              refreshedWeight?.sameMeasurement(original) == true;
                        })))));
              } catch (_) {
                if (mounted) {
                  message('No se pudo verificar el peso clínico. Revisa acceso y conexión.');
                }
              }
              return;
            }
            Navigator.of(workspace).push<void>(MaterialPageRoute(builder: (_) =>
              Scaffold(appBar: AppBar(title: const Text('Cálculo de apoyo a urgencias')),
                body: SingleChildScrollView(padding: const EdgeInsets.all(16),
                  child: CalculationScreen(initialTool: id, tools: [id], startWithMenu: false,
                    referenceLibrary: widget.referenceLibrary, clinicId: widget.member.clinicId)))));
          },

          saveEvent: (event) async {
            if (!mounted || widget.member.clinicId != original.clinicId ||
                widget.member.userId != original.userId ||
                source.client.auth.currentUser?.id != original.userId) {
              throw StateError('Contexto clínico cambiado');
            }
            final fields = Map<String, dynamic>.from(event['fields'] as Map);
            final observed = times.putIfAbsent(event, () =>
              DateTime.tryParse((event['observed_at'] ?? fields['observed_at'] ?? '').toString())
                ?? DateTime.now());
            await repository.append(caseId: original.caseId, episodeId: episode,
              kind: event['kind'] as String, observedAt: observed,
              payload: fields, operationId: event['operation_id'] as String? ?? operations.putIfAbsent(event, newOperationId));
          })));
    } catch (_) {
      if (mounted) message('No se pudo consultar Urgencias.');
    }
  }

  Future<void> openAnesthesia() async {
    final bundle = model.selected;
    final source = widget.repository;
    if (bundle == null || source is! AnesthesiaRepository) {
      message('Repositorio de anestesia no disponible.');
      return;
    }
    final repository = source as AnesthesiaRepository;
    final caseId = bundle.caseData.id;
    await model.load(caseId: caseId);
    if (!mounted) return;
    final current = model.selected?.caseData;
    if (!model.permissionsKnown || model.workspace?['can_read'] != true ||
        current == null || current.id != caseId ||
        current.patientId != bundle.caseData.patientId ||
        current.data['clinic_id'] != widget.member.clinicId) {
      message('No se pudo verificar el acceso y contexto clínico de Anestesia.');
      return;
    }
    final canWrite = model.can('act') &&
        model.actScopes.contains('anestesia');
    try {
      final rows = <Map<String, dynamic>>[];
      for (var offset = 0;; offset += 20) {
        final page = await repository.anesthesiaRecords(caseId, offset: offset);
        rows.addAll(page);
        if (page.length < 20) break;
      }
      if (!mounted) return;
      final latest = <String, int>{};
      for (final row in rows) {
        final id = row['procedure_id'] as String;
        final revision = row['revision'] as int;
        if (revision > (latest[id] ?? 0)) latest[id] = revision;
      }
      final choice = await showDialog<int>(context: context, builder: (context) =>
        SimpleDialog(title: const Text('Procedimientos anestésicos'), children: [
          if (canWrite) SimpleDialogOption(onPressed: () => Navigator.pop(context, -1),
            child: const Text('Nuevo procedimiento')),
          for (final (index, row) in rows.indexed)
            SimpleDialogOption(onPressed: () => Navigator.pop(context, index),
              child: Text('${row['recorded_at']} · revisión ${row['revision']}')),
        ]));
      if (!mounted || choice == null) return;
      final row = choice == -1 ? null : rows[choice];
      final procedure = row?['procedure_id'] as String?;
      final revision = row?['revision'] as int? ?? 0;
      final historical = !canWrite || (procedure != null && latest[procedure] != revision);
      var operation = newOperationId();
      Map<String, dynamic>? previous;
      final saved = await Navigator.push<bool>(context, MaterialPageRoute(
        builder: (_) => AnesthesiaScreen(
          patientName: bundle.caseData.patientName,
          species: bundle.caseData.patientSpecies,
          initialRecord: row == null ? null : AnesthesiaRecord.fromJson(
            Map<String, dynamic>.from(row['payload'] as Map)),
          readOnly: historical,
          openTool: (workspace, id, species) async {
            if (id == 'fisiologia' || id == 'laboratorio') {
              final library = widget.referenceLibrary;
              if (library == null) {
                message('Biblioteca no disponible.');
                return;
              }
              Navigator.of(workspace).push<void>(MaterialPageRoute(builder: (_) =>
                ReferenceLibraryScreen(repository: library,
                  clinicId: widget.member.clinicId, initialSection: id,
                  initialSearch: species)));
              return;
            }
            if (id == 'dose') {
              if (historical) {
                message('Abre un procedimiento editable para usar el peso clínico actual.');
                return;
              }
              try {
                final clinic = widget.member.clinicId;
                final user = widget.member.userId;
                final weight = await anesthesiaWeight(bundle.caseData);
                if (!mounted || !workspace.mounted) return;
                if (weight == null) {
                  message('Registra primero un peso en las mediciones del caso.');
                  return;
                }
                Navigator.of(workspace).push<void>(MaterialPageRoute(builder: (_) =>
                  Scaffold(appBar: AppBar(title: const Text('Dosis y peso registrado')),
                    body: SingleChildScrollView(padding: const EdgeInsets.all(16),
                      child: DoseScreen(clinicId: widget.member.clinicId,
                        userId: widget.member.userId, recordedWeight: weight,
                        personalRepository: widget.personalDoses,
                        admin: widget.member.role == ClinicRole.admin,
                        validateRecordedWeight: (original) async {
                          if (!mounted || widget.member.clinicId != clinic ||
                              widget.member.userId != user) {
                            return false;
                          }
                          final current = await anesthesiaWeight(bundle.caseData);
                          return mounted && widget.member.clinicId == clinic &&
                              widget.member.userId == user &&
                              current?.sameMeasurement(original) == true;
                        })))));
              } catch (_) {
                if (mounted) {
                  message('No se pudo verificar el peso clínico. Revisa acceso y conexión.');
                }
              }
              return;
            }
            Navigator.of(workspace).push<void>(MaterialPageRoute(builder: (_) =>
              Scaffold(appBar: AppBar(title: Text(switch (id) {
                'cri' => 'Infusión continua (CRI)',
                'fluids' => 'Fluidoterapia',
                _ => 'Herramienta clínica',
              })),
                body: SingleChildScrollView(padding: const EdgeInsets.all(16),
                  child: CalculationScreen(initialTool: id, tools: [id], startWithMenu: false,
                    referenceLibrary: widget.referenceLibrary, clinicId: widget.member.clinicId)))));
          },
          saveRecord: historical ? null : (record) async {
            final payload = record.toJson();
            if (previous != null && previous.toString() != payload.toString()) {
              operation = newOperationId();
            }
            previous = payload;
            await repository.saveAnesthesia(caseId, procedure, revision, payload, operation);
          },
        ),
      ));
      if (saved == true && mounted) await model.load(caseId: caseId);
    } catch (_) {
      if (mounted) message('No se pudo consultar el historial anestésico.');
    }
  }

  Future<void> openVitals() async {
    final selected = model.selected;
    if (selected == null) return;
    await model.load(caseId: selected.caseData.id);
    if (!mounted || model.selected == null) return;
    if (model.permissionsKnown && !model.can('observe')) {
      message('La autorización cambió. Actualiza antes de continuar.');
      return;
    }
    final bundle = model.selected!;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ClinicalVitalsScreen(
          repository: widget.repository,
          member: widget.member,
          caseData: bundle.caseData,
          latestWeight: latestWeight(bundle),
          referenceLibrary: widget.referenceLibrary,
        ),
      ),
    );
    if (saved == true && mounted) {
      await model.load(caseId: bundle.caseData.id);
    }
  }

  Future<void> revoke(Map<String, dynamic> grant) async {
    final controller = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Revocar autorización'),
        content: TextField(
          controller: controller,
          maxLength: 1000,
          decoration: const InputDecoration(labelText: 'Motivo'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Revocar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (reason == null || reason.isEmpty) return;
    try {
      await widget.repository.revoke(grant['id'], reason, newOperationId());
      if (mounted) await model.load(caseId: model.selected!.caseData.id);
    } catch (_) {
      message('No se revocó. Actualiza antes de reintentar.');
    }
  }

  Widget _clinicalDatum(IconData icon, Color accent, String label, String value) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            VetIconBox(icon: icon, accent: accent, size: 28),
            const SizedBox(width: 8),
            Expanded(
              child: Text('$label: $value'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(switch (widget.initialTarget) {
      ClinicalEntryTarget.cases => 'Casos clínicos y actuaciones',
      ClinicalEntryTarget.emergency => 'Urgencias y cuidados críticos',
      ClinicalEntryTarget.anesthesia => 'Anestesia y analgesia',
    })),
    body: ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final b = model.selected;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (widget.initialTarget != ClinicalEntryTarget.cases)
              Text(widget.initialTarget == ClinicalEntryTarget.emergency
                  ? 'Selecciona el caso del paciente para abrir o continuar un episodio de urgencias.'
                  : 'Selecciona el caso del paciente para abrir o continuar un procedimiento anestésico.')
            else
              const Text(
                'Los documentos firmados conservan su versión original y aparecen aquí como evidencia del expediente. Mediciones y actuaciones se registran por separado y se anexan al caso. ASA y EKG son capturas profesionales, sin interpretación automática.',
              ),
            OutlinedButton.icon(
              onPressed: model.busy
                  ? null
                  : () => model.load(caseId: b?.caseData.id),
              icon: const Icon(VetIcons.refresh),
              label: const Text('Actualizar'),
            ),
            if (model.canCreate)
              FilledButton.icon(
                onPressed: registerCase,
                icon: const Icon(VetIcons.add),
                label: const Text('Registrar caso sin PDF'),
              ),
            if (model.busy) const LinearProgressIndicator(),
            if (model.error != null) Text(model.error!),
            if (model.cases.isEmpty && !model.busy)
              Text(
                model.permissionsKnown
                    ? 'Sin casos disponibles para este acceso. Los formatos no crean consultas automáticamente.'
                    : 'Sin casos disponibles. Crea y confirma un formato clínico en Formatos.',
              ),
            for (final c in model.cases)
              ListTile(
                title: Text('${c.patientName} · ${c.title}'),
                subtitle: Text(
                  '${c.data['clinical_date']} · ${c.data['reason']}',
                ),
                selected: b?.caseData.id == c.id,
                onTap: model.busy ? null : () async {
                  await model.load(caseId: c.id);
                  if (!mounted || model.selected?.caseData.id != c.id) return;
                  switch (widget.initialTarget) {
                    case ClinicalEntryTarget.cases:
                      break;
                    case ClinicalEntryTarget.emergency:
                      await openEmergency();
                    case ClinicalEntryTarget.anesthesia:
                      await openAnesthesia();
                  }
                },
              ),
            if (b != null) ...[
              const Divider(),
              VetCard(
                accent: VetColors.brandSky,
                glassPanel: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    VetSectionHeader(
                      title: b.caseData.title,
                      icon: VetIcons.clipboardPaw,
                      accent: VetColors.brandSky,
                    ),
                    const SizedBox(height: 8),
                    _clinicalDatum(VetIcons.paw, VetColors.mint, 'Paciente', b.caseData.patientName),
                    if (b.caseData.patientSpecies.isNotEmpty)
                      _clinicalDatum(VetIcons.paw, VetColors.mint, 'Especie', b.caseData.patientSpecies),
                    if (b.caseData.data['clinical_date'] != null)
                      _clinicalDatum(VetIcons.calendar, VetColors.violet, 'Fecha clínica', '${b.caseData.data['clinical_date']}'),
                    if ((b.caseData.data['reason']?.toString() ?? '').trim().isNotEmpty)
                      _clinicalDatum(VetIcons.clipboardList, VetColors.brandSky, 'Motivo', '${b.caseData.data['reason']}'),
                  ],
                ),
              ),
              for (final s in b.staff) Text('${s['role']}: ${s['person_id']}'),
              if (b.caseData.data['asa'] != null)
                Text('ASA: ${b.caseData.data['asa']}'),
              if (b.caseData.data['ekg'] != null)
                Text('EKG: ${b.caseData.data['ekg']}'),
              if (model.permissionsKnown)
                ...model
                    .rows('documents')
                    .map(
                      (d) => TextButton.icon(
                        icon: const Icon(VetIcons.documentCheck),
                        onPressed: model.busy
                            ? null
                            : () => original(
                                b.caseData,
                                documentId: d['id'],
                                title: d['title'],
                              ),
                        label: Text(
                          '${d['is_original'] == true ? 'Original firmado' : 'Documento firmado'} · ${d['title']}',
                        ),
                      ),
                    )
              else
                TextButton.icon(
                  icon: const Icon(VetIcons.documentCheck),
                  onPressed: model.busy ? null : () => original(b.caseData),
                  label: const Text('Ver PDF original firmado'),
                ),
              if (model.permissionsKnown
                  ? model.can('observe') || model.can('act')
                  : widget.member.role != ClinicRole.admin)
                Wrap(
                  spacing: 8,
                  children: [
                    if (!model.permissionsKnown || model.can('observe'))
                      FilledButton.icon(
                        onPressed: model.busy ? null : openVitals,
                        icon: const Icon(VetIcons.heartPulse),
                        label: const Text('Registrar constantes'),
                      ),
                    OutlinedButton(
                      onPressed: model.busy ? null : openAnesthesia,
                      child: const Text('Anestesia y analgesia'),
                    ),
                    if (model.permissionsKnown && model.can('act') &&
                        model.actScopes.contains('evaluacion') &&
                        model.actScopes.contains('cuidados'))
                      OutlinedButton(onPressed: model.busy ? null : openEmergency,
                        child: const Text('Urgencias y cuidados críticos')),
                    if (!model.permissionsKnown || model.can('observe'))
                      OutlinedButton(
                        onPressed: model.busy
                            ? null
                            : () => append('observation'),
                        child: const Text('Anexar medición individual'),
                      ),
                    if (!model.permissionsKnown || model.can('act'))
                      OutlinedButton(
                        onPressed: model.busy ? null : () => append('act'),
                        child: const Text('Anexar actuación'),
                      ),
                  ],
                ),
              if (widget.repository is RapidTestProvider)
                OutlinedButton.icon(
                  onPressed: model.busy
                      ? null
                      : () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => RapidTestScreen(
                              repository:
                                  (widget.repository as RapidTestProvider)
                                      .rapidTests,
                              member: widget.member,
                              caseData: b.caseData,
                            ),
                          ),
                        ),
                  icon: const Icon(VetIcons.microscope),
                  label: const Text('Pruebas rápidas del caso'),
                ),
              if (widget.prescribing != null)
                OutlinedButton(
                  onPressed: model.busy
                      ? null
                      : () async {
                          await Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => Scaffold(
                                appBar: AppBar(
                                  title: const Text('Medicación del caso'),
                                ),
                                body: SingleChildScrollView(
                                  padding: const EdgeInsets.all(20),
                                  child: PrescribingScreen(
                                    repository: widget.prescribing!,
                                    clinical: widget.repository,
                                    forms: widget.forms,
                                    member: widget.member,
                                    patientId: b.caseData.patientId,
                                    initialCase: b.caseData.id,
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                  child: const Text('Registro único de medicación / recetas'),
                ),
              const Text(
                'Las aplicaciones de esta hoja se consultan en el registro único de medicación del caso.',
              ),
              const SizedBox(height: 12),
              Text(
                'Constantes estructuradas',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (b.vitals.isEmpty)
                const Text(
                  'Todavía no hay conjuntos de constantes registrados.',
                ),
              for (final v in b.vitals.reversed.take(10))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: VetCard(
                    accent: VetColors.brandSky,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (v['observed_at'] != null)
                          _clinicalDatum(VetIcons.calendarClock, VetColors.violet, 'Medición', '${v['observed_at']}'),
                        if (v['fc'] != null)
                          _clinicalDatum(VetIcons.heartPulse, VetColors.pink, 'FC', '${v['fc']} lpm'),
                        if (v['fr'] != null)
                          _clinicalDatum(VetIcons.waves, VetColors.brandSky, 'FR', '${v['fr']} rpm'),
                        if (v['temperature'] != null)
                          _clinicalDatum(VetIcons.thermometer, VetColors.warning, 'Temp', '${v['temperature']} °C'),
                        if (v['tllc'] != null)
                          _clinicalDatum(VetIcons.clock, VetColors.violet, 'TLLC', '${v['tllc']} s'),
                        if (v['bp_systolic'] != null)
                          _clinicalDatum(VetIcons.heartPulse, VetColors.pink, 'PA sistólica', '${v['bp_systolic']} mmHg'),
                        if (v['bp_diastolic'] != null)
                          _clinicalDatum(VetIcons.heartPulse, VetColors.pink, 'PA diastólica', '${v['bp_diastolic']} mmHg'),
                        if (v['pam'] != null)
                          _clinicalDatum(VetIcons.heartPulse, VetColors.pink, 'PAM', '${v['pam']} mmHg'),
                        if (v['mucosa_color'] != null)
                          _clinicalDatum(VetIcons.drop, VetColors.mint, 'Mucosas', '${vitalMucosaColors[v['mucosa_color']] ?? v['mucosa_color']}'),
                        if (v['mucosa_humidity'] != null)
                          _clinicalDatum(VetIcons.drop, VetColors.brandSky, 'Humedad', '${vitalMucosaHumidity[v['mucosa_humidity']] ?? v['mucosa_humidity']}'),
                        if ((v['notes']?.toString() ?? '').isNotEmpty)
                          Text('${v['notes']}'),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                'Mediciones individuales',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final o in b.observations)
                ListTile(
                  title: Text(
                    '${observationNames[o['kind']]}: ${o['value']} ${o['unit']}',
                  ),
                  subtitle: Text(
                    '${o['observed_at']}\nRealizó: ${o['performed_by']} · Registró: ${o['recorded_by']}\nServidor: ${o['created_at']}\n${o['notes']}\n${o['replaces_id'] == null ? '' : 'Corrección de: ${o['replaces_id']} · ${o['correction_reason']}'}${b.observations.any((x) => x['replaces_id'] == o['id']) ? ' · Sustituida por corrección' : ''}',
                  ),
                ),
              if (model.permissionsKnown
                  ? model.can('correct')
                  : widget.member.role == ClinicRole.mvz &&
                        b.caseData.responsibleId == widget.member.userId)
                for (final o in b.observations.where(
                  (o) =>
                      !b.observations.any((x) => x['replaces_id'] == o['id']),
                ))
                  TextButton(
                    onPressed: model.busy
                        ? null
                        : () => append('observation', correction: o),
                    child: Text(
                      'Corregir ${observationNames[o['kind']]} · ${o['observed_at']}',
                    ),
                  ),
              Text(
                'Actuaciones',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final a in b.acts)
                ListTile(
                  title: Text('${clinicalScopes[a['scope']]} · ${a['notes']}'),
                  subtitle: Text(
                    '${a['observed_at']}\nRealizó: ${a['performed_by']} · Registró: ${a['recorded_by']}\nServidor: ${a['created_at']}',
                  ),
                ),
              Text(
                'Procedimientos autorizados',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Text(
                'Estos permisos no conceden emisión de recetas ni validación de fármacos controlados.',
              ),
              if (model.permissionsKnown && model.can('bind'))
                TextButton(
                  onPressed: () => append('bind'),
                  child: const Text(
                    'Configurar tipo de procedimiento del caso',
                  ),
                ),
              if (model.permissionsKnown
                  ? model.can('authorize')
                  : widget.member.role == ClinicRole.mvz &&
                        b.caseData.responsibleId == widget.member.userId)
                TextButton(
                  onPressed: model.busy ? null : () => append('grant'),
                  child: const Text('Autorizar persona y procedimiento'),
                ),
              for (final a in b.authorizations)
                ListTile(
                  title: Text(
                    '${clinicalScopes[a['scope']]} · ${a['person_id']}',
                  ),
                  subtitle: Text(
                    'Hasta: ${a['valid_until']} · ${a['revoked'] == null ? 'Consultar vigencia por fecha' : 'Revocada: ${a['revoked']['reason']}'}',
                  ),
                  trailing:
                      a['revoked'] == null &&
                          (model.permissionsKnown
                              ? model.can('revoke')
                              : widget.member.role == ClinicRole.mvz &&
                                    b.caseData.responsibleId ==
                                        widget.member.userId)
                      ? IconButton(
                          onPressed: model.busy ? null : () => revoke(a),
                          icon: const Icon(VetIcons.block),
                          tooltip: 'Revocar',
                        )
                      : null,
                ),
            ],
          ],
        );
      },
    ),
  );
}

class ClinicalEntryScreen extends StatefulWidget {
  const ClinicalEntryScreen({
    super.key,
    required this.repository,
    required this.member,
    required this.caseData,
    required this.mode,
    required this.staff,
    this.correction,
  });
  final ClinicalRepository repository;
  final ClinicMembership member;
  final ClinicalCase caseData;
  final String mode;
  final List<Map<String, dynamic>> staff;
  final Map<String, dynamic>? correction;
  @override
  State<ClinicalEntryScreen> createState() => _ClinicalEntryScreenState();
}

class _ClinicalEntryScreenState extends State<ClinicalEntryScreen> {
  late String kind = widget.correction?['kind'] ?? 'fc';
  String scope = 'evaluacion', correctionReason = '';
  late String person = widget.member.userId;
  late String instant = widget.correction == null
      ? DateTime.now().toUtc().toIso8601String()
      : DateTime.parse(
          widget.correction!['observed_at'],
        ).toUtc().toIso8601String();
  String value = '',
      notes = '',
      until = DateTime.now()
          .toUtc()
          .add(const Duration(hours: 12))
          .toIso8601String();
  bool busy = false;
  String? error;
  String operation = newOperationId(), lastPayload = '';
  Future<void> save() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final payload =
          '$kind|$scope|$person|$instant|$value|$notes|$until|$correctionReason';
      if (lastPayload.isNotEmpty && lastPayload != payload) {
        operation = newOperationId();
      }
      lastPayload = payload;
      if (widget.mode == 'observation') {
        await widget.repository.observation(widget.caseData.id, {
          'kind': kind,
          'value': value,
          'unit': observationUnits[kind],
          'observed_at': instant,
          'performed_by': person,
          'notes': notes,
          if (widget.correction != null)
            'replaces_id': widget.correction!['id'],
          if (widget.correction != null) 'correction_reason': correctionReason,
        }, operation);
      } else if (widget.mode == 'grant') {
        await widget.repository.authorize(
          widget.caseData.id,
          person,
          scope,
          until,
          operation,
        );
      } else {
        if (notes.trim().isEmpty) {
          throw const FormatException('Describe la actuación.');
        }
        await widget.repository.act(
          widget.caseData.id,
          scope,
          notes,
          person,
          instant,
          operation,
        );
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e.message
              : 'No se guardó. Revisa autorización, persona, hora y conexión.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final observation = widget.mode == 'observation',
        grant = widget.mode == 'grant';
    return Scaffold(
      appBar: AppBar(
        title: Text(
          grant
              ? 'Autorizar procedimiento'
              : observation
              ? 'Anexar medición'
              : 'Anexar actuación',
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Cada registro conserva quién realizó el acto, quién lo capturó y la hora del servidor. Se anexa al caso; no se sobrescribe.',
          ),
          if (observation)
            DropdownButtonFormField<String>(
              initialValue: kind,
              decoration: const InputDecoration(labelText: 'Medición'),
              items: [
                for (final e in observationNames.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text('${e.value} (${observationUnits[e.key]})'),
                  ),
              ],
              onChanged: busy || widget.correction != null
                  ? null
                  : (v) => setState(() => kind = v!),
            ),
          if (!observation)
            DropdownButtonFormField<String>(
              initialValue: scope,
              decoration: const InputDecoration(labelText: 'Procedimiento'),
              items: [
                for (final e in clinicalScopes.entries.where(
                  (e) => grant || e.key != 'observaciones',
                ))
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: busy ? null : (v) => setState(() => scope = v!),
            ),
          DropdownButtonFormField<String>(
            initialValue: widget.staff.any((p) => p['id'] == person)
                ? person
                : null,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: grant ? 'Persona autorizada' : 'Quién realizó',
            ),
            items: [
              for (final p in widget.staff.where(
                (p) =>
                    grant ||
                    widget.member.role == ClinicRole.mvz ||
                    p['id'] == widget.member.userId,
              ))
                DropdownMenuItem(
                  value: p['id'] as String,
                  child: Text('${p['label']} · ${p['role']}'),
                ),
            ],
            onChanged: busy ? null : (v) => setState(() => person = v!),
          ),
          TextFormField(
            initialValue: grant ? until : instant,
            enabled: !busy,
            decoration: InputDecoration(
              labelText: grant
                  ? 'Vigente hasta (UTC)'
                  : 'Fecha y hora observada (UTC)',
              helperText: 'AAAA-MM-DDTHH:MM:SSZ',
            ),
            onChanged: (v) {
              if (grant) {
                until = v;
              } else {
                instant = v;
              }
            },
          ),
          if (observation)
            TextFormField(
              enabled: !busy,
              decoration: InputDecoration(
                labelText: 'Valor (${observationUnits[kind]})',
              ),
              onChanged: (v) => value = v,
            ),
          if (!grant)
            TextFormField(
              enabled: !busy,
              maxLines: null,
              maxLength: 4000,
              decoration: InputDecoration(
                labelText: observation
                    ? 'Observaciones'
                    : 'Actuación y hallazgos',
              ),
              onChanged: (v) => notes = v,
            ),
          if (!grant && widget.correction != null) const SizedBox(height: 12),
          if (widget.correction != null)
            TextFormField(
              enabled: !busy,
              maxLength: 1000,
              decoration: const InputDecoration(
                labelText: 'Motivo de corrección',
              ),
              onChanged: (v) => correctionReason = v,
            ),
          if (error != null) Text(error!),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(
              busy
                  ? 'Guardando…'
                  : grant
                  ? 'Autorizar'
                  : 'Guardar entrada anexa',
            ),
          ),
        ],
      ),
    );
  }
}
