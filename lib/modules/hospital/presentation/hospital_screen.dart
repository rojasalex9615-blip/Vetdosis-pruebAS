import 'treatment_summary.dart';
import '../../../vet_ui/vet_format.dart';
import 'stay_indicators.dart';
import '../../../core/widgets/neu_depth_action.dart';
import '../../../core/widgets/glass_surface.dart';
import '../../../core/widgets/brand_progress.dart';
import '../../../core/widgets/action_pastels.dart';
import 'cage_board.dart';
import '../../../core/widgets/app_heading_scope.dart';
import '../data/hospital_draft_store.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../core/widgets/accent_glow.dart';
import '../../../core/widgets/neu_header_card.dart';
import '../../../core/widgets/workspace_panel.dart';
import '../domain/hospital_history.dart';
import 'hospital_history_screen.dart';
import '../../patients/domain/patient_contacts.dart';
import '../../patients/presentation/patient_contact_panel.dart';
import 'package:flutter/material.dart';
import '../../auth/domain/clinic_membership.dart';
import '../../patients/domain/patient_repository.dart';
import '../../patients/domain/patient_models.dart' show VetPatient;
import '../application/hospital_alerts.dart';
import '../application/hospital_push_service.dart';
import '../domain/hospital_models.dart';
import '../domain/hospital_care.dart';
import 'hospital_care_form.dart';
import 'hospital_care_results_screen.dart';
import 'hospital_automation_screen.dart';
import 'hospital_isolation_actions.dart';
import 'hospital_weight_screen.dart';
import '../../forms/clinical/clinical_repository.dart';
import '../domain/hospital_repository.dart';
import '../data/supabase_hospital_repository.dart';
import '../data/supabase_hospital_monitoring_repository.dart';
import 'hospital_view_model.dart';
import 'hospital_forms.dart';
import 'hospital_monitoring_screen.dart';
import '../../../vet_ui/vet_icons.dart';

class HospitalScreen extends StatefulWidget {
  const HospitalScreen({
    super.key,
    required this.repository,
    required this.patients,
    required this.member,
    required this.alerts,
    this.pushService,
    this.onRecordMedication,
    this.onOpenForms,
    this.clinical,
    this.onCalculateWeight,
    this.contextIsCurrent,
    this.sessionChanges,
    this.initialPatientId,
    this.initialStayId,
    this.draftStore,
    this.initialInstructions,
    this.monitoringEnabled = false,
  });
  final String? initialPatientId, initialStayId;
  final HospitalDraftStore? draftStore;
  final String? initialInstructions;

  /// Enable only after the proposed monitoring RPC has been installed.
  final bool monitoringEnabled;
  final HospitalRepository repository;
  final PatientRepository patients;
  final ClinicMembership member;
  final HospitalAlerts alerts;
  final HospitalPushService? pushService;
  final ClinicalRepository? clinical;
  final HospitalWeightCalculation? onCalculateWeight;
  final bool Function(ClinicMembership)? contextIsCurrent;
  final Listenable? sessionChanges;
  final Future<void> Function(HospitalTask)? onRecordMedication;
  final Future<void> Function(VetPatient)? onOpenForms;
  @override
  State<HospitalScreen> createState() => _HospitalScreenState();
}

enum _HospitalView { cards, board, hours }

class _HospitalScreenState extends State<HospitalScreen> {
  late final HospitalViewModel model;
  HospitalIsolationActions get isolationActions => HospitalIsolationActions(
    model,
    () => mounted && (widget.contextIsCurrent?.call(widget.member) ?? true),
  );
  DateTime day = DateTime.now();
  _HospitalView view = _HospitalView.cards;
  String? boardStay;
  final _expandedVitals = <(String, String, String, String, DateTime), bool>{};
  final viewStart = GlobalKey();

  void changeView(_HospitalView next, {String? stayId}) {
    setState(() {
      view = next;
      boardStay = stayId;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = viewStart.currentContext;
      if (mounted && target != null) Scrollable.ensureVisible(target);
    });
  }

  Widget taskSummary(BuildContext context, List<HospitalTask> pending) {
    final now = model.now();
    final urgent = pending
        .where(
          (t) => const {
            TaskUrgency.due,
            TaskUrgency.escalated,
          }.contains(t.urgency(now)),
        )
        .length;
    final colors = Theme.of(context).colorScheme;
    final glass =
        Theme.of(context).extension<WorkspaceStyle>()?.neumorphic == true &&
        !MediaQuery.highContrastOf(context);
    final dark = colors.brightness == Brightness.dark;
    final alert = urgent > 0;
    final tint = alert ? const Color(0xffff466d) : vividAccent(colors.primary);
    final ink = glass
        ? (alert
              ? (dark ? const Color(0xffffced8) : const Color(0xff861735))
              : colors.onSurface)
        : (alert ? colors.onErrorContainer : colors.onSecondaryContainer);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: glass
              ? null
              : (alert ? colors.errorContainer : colors.secondaryContainer),
          borderRadius: BorderRadius.circular(14),
          border: glass ? Border.all(color: tint.withValues(alpha: .32)) : null,
          boxShadow:
              glass &&
                  alert &&
                  Theme.of(context).extension<AccentGlowStyle>()?.enabled ==
                      true
              ? [
                  BoxShadow(
                    color: tint.withValues(alpha: dark ? .34 : .24),
                    blurRadius: 14,
                    spreadRadius: 1,
                    blurStyle: BlurStyle.outer,
                  ),
                ]
              : null,
          gradient: glass
              ? RadialGradient(
                  center: Alignment.centerLeft,
                  radius: 1,
                  colors: [
                    tint.withValues(alpha: dark ? .24 : .18),
                    tint.withValues(alpha: dark ? .12 : .07),
                  ],
                )
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(
                urgent > 0 ? Icons.alarm_on_rounded : Icons.schedule_rounded,
                color: ink,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  [
                    'Pendientes del día: ${pending.length}',
                    if (urgent > 0) 'Con aviso activo: $urgent',
                  ].join(' · '),
                  style: TextStyle(fontWeight: FontWeight.w600, color: ink),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Iterable<HospitalStay> get visibleStays => model.snapshot.stays.where(
    (s) =>
        (widget.initialPatientId == null ||
            s.patientId == widget.initialPatientId) &&
        (widget.initialStayId == null || s.id == widget.initialStayId),
  );

  Future<void> openMonitoring(HospitalStay stay) async {
    final hospital = widget.repository;
    if (hospital is! SupabaseHospitalRepository ||
        model.snapshot.permissions?['hospital.read'] != true ||
        !(widget.contextIsCurrent?.call(widget.member) ?? true)) {
      return;
    }
    final monitoring = SupabaseHospitalMonitoringRepository(hospital.client);
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => HospitalMonitoringScreen(
          stay: stay,
          member: widget.member,
          loadRows: () => monitoring.rows(widget.member, stay),
          append: (payload, operationId) =>
              monitoring.append(widget.member, stay, payload, operationId),
          contextIsCurrent: () =>
              mounted && (widget.contextIsCurrent?.call(widget.member) ?? true),
          canWrite: model.snapshot.permissions?['hospital.report'] == true,
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    model = HospitalViewModel(widget.repository, widget.member, widget.alerts);
    model.start();
  }

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  Future<void> moveCage(HospitalStay stay) async {
    final repository = widget.repository as HospitalLocationRepository;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => HospitalCageForm(
          stay: stay,
          save: (cage, reason, operation) => model.mutate(
            () => repository.moveCage(
              widget.member.clinicId,
              stay,
              cage,
              reason,
              operation,
            ),
            permission: 'hospital.manage',
          ),
        ),
      ),
    );
  }

  Widget cageHistoryTile(Map<String, dynamic> row) {
    final details = row['details'] is Map ? row['details'] as Map : const {};
    String label(Object? value) =>
        value == null || value.toString().trim().isEmpty
        ? 'Sin asignar'
        : value.toString();
    final changed = row['action'] == 'hospital_cage_changed';
    final actor = row['actor_id']?.toString() ?? '';
    final author = actor == widget.member.userId
        ? 'Tú'
        : actor.isEmpty
        ? 'Autor no disponible'
        : 'Integrante · ${actor.substring(0, actor.length < 8 ? actor.length : 8)}';
    final instant = DateTime.tryParse(row['at']?.toString() ?? '')?.toLocal();
    return ListTile(
      title: Text(changed ? 'Cambio de jaula' : 'Ingreso'),
      subtitle: Text(
        '${instant ?? ''} · $author\n${changed
            ? '${label(details['from'])} → ${label(details['to'])}'
            : details.containsKey('cage')
            ? label(details['cage'])
            : 'Ubicación no registrada en este evento'}${details['reason'] == null ? '' : '\n${details['reason']}'}',
      ),
    );
  }

  Future<void> cageHistory(HospitalStay stay) async {
    try {
      final rows = await (widget.repository as HospitalLocationRepository)
          .cageHistory(widget.member.clinicId, stay.id);
      if (!mounted) return;
      await showGlassDialog<void>(
        context: context,
        builder: (_) => AlertDialog(
          title: Text('Ubicación · ${stay.patientName}'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (rows.isEmpty) const Text('Sin cambios registrados.'),
                  for (final row in rows) cageHistoryTile(row),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cerrar'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo consultar el historial de ubicación.'),
          ),
        );
      }
    }
  }

  Future<void> admit() async {
    try {
      final patients = await widget.patients.patients(widget.member.clinicId);
      if (!mounted) return;
      final repository = widget.repository;
      final clinicId = widget.member.clinicId;
      final optionalCage = model.snapshot.optionalCage;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => HospitalAdmitForm(
            patients: patients,
            optionalCage: optionalCage,
            save: (patient, cage, op) async {
              try {
                await repository.admit(clinicId, patient, cage, op);
                return true;
              } catch (_) {
                return false;
              }
            },
          ),
        ),
      );
      if (mounted) await model.refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudieron consultar los pacientes.'),
          ),
        );
      }
    }
  }

  Future<void> scheduleCare(HospitalStay stay, HospitalCareKind kind) async {
    bool current() =>
        mounted &&
        !model.disposed &&
        (widget.contextIsCurrent?.call(widget.member) ?? true);
    if (!current() || !model.canScheduleCare) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => HospitalCareForm(
          stay: stay,
          kind: kind,
          reviewTypes: List.of(model.snapshot.reviewTypes),
          draftStore: widget.draftStore,
          member: widget.member,
          isCurrent: current,
          sessionChanges: widget.sessionChanges,
          save: (procedure, draft, times, delay, operation) => current()
              ? model.scheduleCare(
                  stay,
                  procedure,
                  draft,
                  times,
                  delay,
                  operation,
                )
              : Future.value(false),
        ),
      ),
    );
  }

  Future<void> prescribe(HospitalStay stay) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => HospitalOrderForm(
          stay: stay,
          initialLabel: widget.initialInstructions == null
              ? null
              : 'Revisión de fluidoterapia',
          initialInstructions: widget.initialPatientId == stay.patientId
              ? widget.initialInstructions
              : null,
          reviewTypes: model.snapshot.typedReviews
              ? model.snapshot.reviewTypes
              : null,
          save: (kind, label, instructions, times, delay, op) => model.mutate(
            () => model.snapshot.typedReviews
                ? (widget.repository as HospitalReviewRepository)
                      .scheduleReview(
                        widget.member.clinicId,
                        stay.id,
                        kind,
                        label,
                        instructions,
                        times,
                        delay,
                        op,
                      )
                : widget.repository.prescribe(
                    widget.member.clinicId,
                    stay.id,
                    kind,
                    label,
                    instructions,
                    times,
                    delay,
                    op,
                  ),
            physician: true,
            permission: 'hospital.schedule',
          ),
        ),
      ),
    );
  }

  Future<String?> reason(
    String title, {
    HospitalStay? stay,
    HospitalTask? task,
    int? delay,
  }) async {
    var input = '';
    String? error;
    final result = await showGlassDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          void confirm() {
            try {
              Navigator.pop(context, hospitalText(input, max: 500));
            } on FormatException {
              setState(() => error = 'Escribe el motivo.');
            }
          }

          return AlertDialog(
            scrollable: true,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 24,
            ),
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (stay != null && task != null) TreatmentSummary(stay, task),
                if (delay != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Text('Posponer solo el aviso · $delay min'),
                  ),
                TextField(
                  onChanged: (value) => input = value,
                  maxLength: 500,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Motivo obligatorio',
                  ),
                ),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Volver'),
              ),
              if (task != null && delay == null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error,
                    iconColor: Theme.of(context).colorScheme.error,
                    side: BorderSide(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  icon: const Icon(Icons.block),
                  onPressed: confirm,
                  label: const Text('Cancelar indicación'),
                )
              else
                FilledButton.icon(
                  icon: Icon(task == null ? Icons.check : Icons.snooze),
                  onPressed: confirm,
                  label: Text(task == null ? 'Confirmar' : 'Posponer aviso'),
                ),
            ],
          );
        },
      ),
    );
    return result;
  }

  Future<void> automation(String? stayId) async {
    final source = widget.repository;
    if (!model.snapshot.automationEnabled ||
        source is! HospitalAutomationRepository) {
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => HospitalAutomationScreen(
          repository: source as HospitalAutomationRepository,
          member: widget.member,
          stayId: stayId,
          pushService: widget.pushService,
        ),
      ),
    );
    if (mounted) await model.refresh();
  }

  Future<void> careResults(String? taskId) async {
    final source = widget.repository;
    if (!model.snapshot.careResultsEnabled ||
        source is! HospitalCareResultRepository) {
      return;
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => HospitalCareResultsScreen(
          repository: source as HospitalCareResultRepository,
          member: widget.member,
          taskId: taskId,
        ),
      ),
    );
    if (mounted) await model.refresh();
  }

  Future<void> perform(HospitalStay stay, HospitalTask task) async {
    if (task.prescriptionItemId != null) {
      if (widget.onRecordMedication == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Esta tarea requiere registrar cantidad y lote en el registro de medicación.',
            ),
          ),
        );
        return;
      }
      await widget.onRecordMedication!(task);
      if (mounted) await model.refresh();
      return;
    }
    bool checked = false;
    final yes = await showGlassDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 24,
          ),
          title: Text(
            task.kind == 'medicacion'
                ? 'Confirmar administración'
                : 'Confirmar cuidado / revisión',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TreatmentSummary(stay, task),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'Confirmo que ya se realizó para este paciente.',
                ),
                value: checked,
                onChanged: (v) => setState(() => checked = v ?? false),
              ),
              Text(
                'El servidor registrará tu usuario y la hora actual.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Volver'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.check_circle_outline),
              onPressed: checked ? () => Navigator.pop(context, true) : null,
              label: Text(
                task.kind == 'medicacion'
                    ? 'Registrar dosis'
                    : 'Registrar cuidado',
              ),
            ),
          ],
        ),
      ),
    );
    if (yes == true && mounted) await model.perform(task);
  }

  Future<void> medicationFollowup(
    HospitalStay stay,
    HospitalTask task,
    HospitalResolutionAction action,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => HospitalResolutionForm(
          stay: stay,
          task: task,
          action: action,
          save: (minutes, why, operation) => model.followup(
            task,
            action == HospitalResolutionAction.snooze ? 'snooze' : 'not_given',
            minutes,
            why,
            operation,
          ),
        ),
      ),
    );
  }

  Future<void> reviewDischarge(HospitalStay stay) async {
    if (!model.snapshot.reviewedDischarge) {
      final why = await reason(
        'Registrar alta y cancelar todas las tareas pendientes',
      );
      if (why != null && mounted) await model.discharge(stay, why);
      return;
    }
    final source = widget.repository;
    if (source is! HospitalResolutionRepository) return;
    try {
      final preview = await (source as HospitalResolutionRepository)
          .dischargePreview(widget.member.clinicId, stay);
      if (!mounted) return;
      if (preview.stayId != stay.id) {
        throw const FormatException('Estancia distinta.');
      }
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => HospitalResolutionForm(
            stay: stay,
            preview: preview,
            isolationCleaning: model.snapshot.isolationAreas.any(
              (a) => a.stayId == stay.id && !a.ready,
            ),
            action: HospitalResolutionAction.discharge,
            save: (_, why, operation) =>
                model.confirmDischarge(stay, preview, why, operation),
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'No se pudo revisar el alta. Actualiza y comprueba tus permisos.',
            ),
          ),
        );
      }
    }
  }

  Future<void> snooze(HospitalStay stay, HospitalTask task) async {
    int? minutes;
    final amount = await showGlassDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 24,
          ),
          title: const Text('Posponer el aviso'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              TreatmentSummary(stay, task),
              const Text(
                'Solo cambia el aviso. Se conserva el horario original.',
              ),
              for (final row in const [
                [5, 10],
                [15, 30],
              ])
                Row(
                  spacing: 8,
                  children: [
                    for (final m in row)
                      Expanded(
                        child: ChoiceChip(
                          label: Text('$m min'),
                          selected: minutes == m,
                          onSelected: (_) => setState(() => minutes = m),
                        ),
                      ),
                  ],
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: minutes == null
                  ? null
                  : () => Navigator.pop(context, minutes),
              child: const Text('Continuar'),
            ),
          ],
        ),
      ),
    );
    if (amount == null || !mounted) return;
    final why = await reason(
      'Motivo de posposición',
      stay: stay,
      task: task,
      delay: amount,
    );
    if (why != null && mounted) await model.snooze(task, amount, why);
  }

  Widget taskCard(
    HospitalStay stay,
    HospitalTask task, {
    bool compact = false,
  }) {
    final now = model.now();
    final urgency = task.urgency(now);
    final actionable =
        task.state == HospitalTaskState.pending && !now.isBefore(task.dueAt);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final neu = theme.extension<WorkspaceStyle>()?.neumorphic == true &&
        !MediaQuery.highContrastOf(context);
    final (icon, tone) = switch (urgency) {
      TaskUrgency.done => (Icons.check_circle_outline, dark ? const Color(0xff64e4cc) : const Color(0xff00695c)),
      TaskUrgency.scheduled => (Icons.schedule, dark ? const Color(0xff92caff) : const Color(0xff235d96)),
      TaskUrgency.snoozed => (Icons.snooze, dark ? const Color(0xffcfadff) : const Color(0xff65409c)),
      TaskUrgency.due => (Icons.hourglass_top, dark ? const Color(0xffffca76) : const Color(0xff884c00)),
      TaskUrgency.escalated => (Icons.warning_amber_rounded, theme.colorScheme.error),
      TaskUrgency.cancelled => (Icons.block, theme.colorScheme.onSurfaceVariant),
    };
    final status = switch (urgency) {
      TaskUrgency.done =>
        task.kind == 'medicacion' ? 'Administrado' : 'Realizado',
      TaskUrgency.cancelled =>
        task.resolutionKind == 'not_given'
            ? 'No se aplicó'
            : task.resolutionKind == 'discharge'
            ? 'Cancelada por alta'
            : 'Cancelado',
      TaskUrgency.scheduled => 'Programado',
      TaskUrgency.snoozed => 'Aviso pospuesto',
      TaskUrgency.escalated => 'Retraso · revisión prioritaria',
      TaskUrgency.due => 'Pendiente: horario cumplido',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: VetCard(
        accent: neu ? tone : null,
        glassPanel: dark && actionable,
        padding: EdgeInsets.all(compact ? 10 : 16),
        radius: compact ? 16 : 22,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Row(
              children: [
                if (neu)
                  VetIconBox(
                    icon: icon,
                    accent: tone,
                    size: compact ? 34 : 42,
                    softGlyphGlow: true,
                  )
                else
                  AccentGlow(
                    color: tone,
                    radius: 12,
                    emphasis: .45,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: tone.withValues(alpha: dark ? .15 : .09),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(icon, color: tone, size: 20),
                    ),
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 3,
                    children: [
                      Text(
                        '${task.dueAt.toLocal().toString().substring(11, 16)} · ${task.label}',
                        style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text(status, style: theme.textTheme.labelLarge?.copyWith(
                        color: tone, fontWeight: FontWeight.bold,
                      )),
                    ],
                  ),
                ),
              ],
            ),
            if (task.instructions.isNotEmpty) Text(task.instructions),
            if (actionable && (task.snoozedUntil?.isAfter(now) ?? false))
              Text(
                'Aviso pospuesto hasta ${VetFormat.dateTimeFromIso(task.snoozedUntil)} · ${task.kind == 'medicacion' ? 'no registrado como administrado' : 'sin realizar'}',
              ),
            if (task.resolutionKind != null)
              Text(
                'Registró: ${task.cancelledBy == widget.member.userId ? 'Tú' : task.cancelledBy} · ${task.cancelledAt == null ? 'Sin hora registrada' : VetFormat.dateTimeFromIso(task.cancelledAt)}\nMotivo: ${task.cancelReason}',
              ),
            if (task.state == HospitalTaskState.done)
              Text(
                'Registró la realización: ${task.performedBy}\n${task.medicationRecordId == null ? 'Hora del servidor' : 'Hora observada de aplicación'}: ${task.performedAt == null ? 'Sin hora registrada' : VetFormat.dateTimeFromIso(task.performedAt)}',
              ),
            if (model.snapshot.careResultsEnabled &&
                widget.repository is HospitalCareResultRepository &&
                task.kind == 'revision' &&
                task.prescriptionItemId == null)
              TextButton(
                onPressed: model.busy ? null : () => careResults(task.id),
                child: const Text('Resultado del cuidado'),
              ),
            if (task.state == HospitalTaskState.pending)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  NeuDepthAction(
                    icon: const Icon(Icons.edit_note_rounded),
                    onPressed:
                        model.busy ||
                            !actionable ||
                            !model.canTask(task, 'perform')
                        ? null
                        : () => perform(stay, task),
                    label: Text(
                      task.kind == 'medicacion'
                          ? 'Registrar administración'
                          : 'Registrar cuidado / revisión',
                    ),
                  ),
                  NeuDepthAction(
                    secondary: true,
                    icon: const Icon(Icons.snooze_rounded),
                    onPressed:
                        model.busy ||
                            !actionable ||
                            !model.canTask(task, 'snooze') ||
                            task.snoozeCount >= 3
                        ? null
                        : () =>
                              task.kind == 'medicacion' &&
                                  model.snapshot.medicationFollowup
                              ? medicationFollowup(
                                  stay,
                                  task,
                                  HospitalResolutionAction.snooze,
                                )
                              : snooze(stay, task),
                    label: const Text('Posponer aviso'),
                  ),
                  if (task.kind == 'medicacion' &&
                      model.snapshot.medicationFollowup &&
                      model.canTask(task, 'not_given') &&
                      widget.repository is HospitalResolutionRepository)
                    TextButton(
                      onPressed: model.busy || !actionable
                          ? null
                          : () => medicationFollowup(
                              stay,
                              task,
                              HospitalResolutionAction.notGiven,
                            ),
                      child: const Text('No se aplicó'),
                    ),
                  if (model.canTask(task, 'cancel'))
                    TextButton(
                      onPressed: model.busy
                          ? null
                          : () async {
                              final why = await reason(
                                'Cancelar esta indicación',
                                stay: stay, task: task,
                              );
                              if (why != null && mounted) {
                                await model.cancel(task, why);
                              }
                            },
                      child: const Text('Cancelar'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  bool onDay(HospitalTask task) {
    final local = task.dueAt.toLocal();
    return local.year == day.year &&
        local.month == day.month &&
        local.day == day.day;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([model, widget.sessionChanges]),
    builder: (context, _) {
      final waiting = model.snapshot.tasks
          .where(
            (t) => [
              TaskUrgency.due,
              TaskUrgency.escalated,
            ].contains(t.urgency(model.now())),
          )
          .length;
      final tasks = model.snapshot.tasks.where(onDay).toList();
      final pending = <String, List<HospitalTask>>{};
      for (final task in tasks) {
        if (task.state == HospitalTaskState.pending) {
          (pending[task.stayId] ??= []).add(task);
        }
      }
      final sheet = model.snapshot;
      final member = widget.member;
      final clinical = widget.clinical;
      Widget indicators(HospitalStay stay) {
        bool current() => mounted && identical(model.snapshot, sheet) &&
            !model.busy && model.error == null &&
            member.clinicId == stay.clinicId &&
            widget.member.userId == member.userId &&
            widget.member.clinicId == member.clinicId &&
            widget.member.role == member.role &&
            widget.clinical == clinical &&
            (widget.contextIsCurrent?.call(member) ?? true);
        if (!current()) return const SizedBox.shrink();
        final allowed = sheet.permissions?['hospital.read'] == true;
        final canRead = allowed && model.access.clinical &&
            clinical is ClinicalPermissionRepository;
        final scope = (member.userId, stay.clinicId, stay.patientId, stay.id, stay.admittedAt);
        return StayIndicators(
          key: ValueKey((sheet, stay.id, member.userId, canRead)),
          day: day,
          tasks: tasks.where((t) => t.stayId == stay.id).toList(),
          expanded: _expandedVitals[scope] ??
              (boardStay == stay.id || widget.initialStayId == stay.id),
          onExpansion: (open) => _expandedVitals[scope] = open,
          load: canRead ? () => readStayVitals(
            repository: clinical!,
            stay: stay,
            current: current,
            now: model.now(),
          ) : null,
          monitor: allowed && widget.monitoringEnabled &&
                  widget.repository is SupabaseHospitalRepository
              ? () => openMonitoring(stay)
              : null,
        );
      }

      final hours = tasks.map((t) => t.dueAt.toLocal().hour).toSet().toList()
        ..sort();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppPageHeading(
            title: 'Hospitalización',
            screens: {'Hospitalización'},
          ),
          if (widget.initialInstructions != null)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Selecciona programar una revisión en la ficha de este paciente. Revisa el borrador, elige el procedimiento y los horarios antes de guardar. Si no está hospitalizado, registra primero su ingreso.',
              ),
            ),
          if (waiting > 0)
            Semantics(
              liveRegion: true,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    waiting == 1
                        ? '1 tarea pendiente de atención. Revisa la hoja antes de administrar.'
                        : '$waiting tareas pendientes de atención. Revisa la hoja antes de administrar.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ),
          if (model.snapshot.dutyRouting)
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: VetNotice(
                icon: VetIcons.clock,
                text:
                    'Avisos por turnos: el servidor selecciona a quienes trabajan. El plan de alarmas locales se retira al actualizar esta hoja.',
                kind: VetBadgeKind.information,
              ),
            ),
          if (widget.alerts.status.isNotEmpty ||
              widget.alerts.backend.timingNotice.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: VetNotice(
                icon: VetIcons.bell,
                text: [
                  if (widget.alerts.status.isNotEmpty) widget.alerts.status,
                  if (widget.alerts.backend.timingNotice.isNotEmpty)
                    widget.alerts.backend.timingNotice,
                ].join(' '),
                kind: VetBadgeKind.warning,
              ),
            ),
          LayoutBuilder(
            builder: (context, constraints) {
              final stacked =
                  constraints.maxWidth < 420 ||
                  MediaQuery.textScalerOf(context).scale(16) > 20;
              final admission = NeuDepthAction(
                onPressed: model.busy ? null : admit,
                icon: const Icon(VetIcons.add),
                label: const Text('Ingresar paciente'),
              );
              final refresh = NeuDepthAction(
                secondary: true,
                onPressed: model.busy ? null : () => model.refresh(),
                icon: const Icon(VetIcons.refresh),
                label: const Text('Actualizar hoja'),
              );
              if (stacked) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (model.canManageAdmission) ...[
                      admission,
                      const SizedBox(height: 8),
                    ],
                    refresh,
                  ],
                );
              }
              return Row(
                children: [
                  if (model.canManageAdmission) ...[
                    Expanded(child: admission),
                    const SizedBox(width: 8),
                  ],
                  Expanded(child: refresh),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (widget.alerts.backend.supported) ...[
                  OutlinedButton.icon(
                    style: ActionPastel.peach.inTheme(context),
                    onPressed: () async {
                      await widget.alerts.enable();
                      await model.refresh();
                    },
                    icon: const Icon(VetIcons.bell, size: 16),
                    label: const Text('Permisos de avisos'),
                  ),
                  const SizedBox(width: 8),
                ],
                if (widget.alerts.enabled) ...[
                  TextButton.icon(
                    onPressed: widget.alerts.disable,
                    icon: const Icon(VetIcons.close, size: 16),
                    label: const Text('Desactivar avisos'),
                  ),
                  const SizedBox(width: 8),
                ],
                if (model.snapshot.automationEnabled &&
                    widget.repository is HospitalAutomationRepository) ...[
                  OutlinedButton.icon(
                    style: ActionPastel.lilac.inTheme(context),
                    onPressed: model.busy ? null : () => automation(null),
                    icon: const Icon(VetIcons.checklist, size: 16),
                    label: const Text('Órdenes diarias'),
                  ),
                  const SizedBox(width: 8),
                ],
                if (model.snapshot.isolationEnabled &&
                    widget.repository is HospitalIsolationRepository) ...[
                  OutlinedButton.icon(
                    style: ActionPastel.mint.inTheme(context),
                    onPressed: model.busy
                        ? null
                        : () => isolationActions.history(context, null),
                    icon: const Icon(VetIcons.shieldBug, size: 16),
                    label: const Text('Bitácora aislamiento'),
                  ),
                  const SizedBox(width: 8),
                ],
                if (model.snapshot.careResultsEnabled &&
                    widget.repository is HospitalCareResultRepository) ...[
                  OutlinedButton.icon(
                    style: ActionPastel.sky.inTheme(context),
                    onPressed: model.busy ? null : () => careResults(null),
                    icon: const Icon(VetIcons.history, size: 16),
                    label: const Text('Historial de cuidados'),
                  ),
                  const SizedBox(width: 8),
                ],
                if (widget.repository is HospitalHistoryRepository &&
                    model.snapshot.permissions?['hospital.read'] == true) ...[
                  OutlinedButton.icon(
                    style: ActionPastel.lilac.inTheme(context),
                    onPressed: model.busy
                        ? null
                        : () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => HospitalHistoryScreen(
                                repository:
                                    widget.repository
                                        as HospitalHistoryRepository,
                                clinic: widget.member.clinicId,
                                identityChanges:
                                    widget.sessionChanges ?? widget.alerts,
                                isCurrent: () =>
                                    mounted &&
                                    (widget.contextIsCurrent?.call(
                                          widget.member,
                                        ) ??
                                        true),
                              ),
                            ),
                          ),
                    icon: const Icon(VetIcons.clipboardCheck, size: 16),
                    label: const Text('Altas'),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          for (final area in model.snapshot.isolationAreas.where(
            (a) => a.ready,
          ))
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('DESINFECCIÓN PENDIENTE · ${area.cageLabel}'),
                    Text(
                      '${area.patientName} · Liberada: ${area.releasedAt?.toLocal()}',
                    ),
                    Text.rich(vetLabelSpan('Referencia', area.reference)),
                    if (model.isolationPermission('hospital.isolation.handle'))
                      OutlinedButton(
                        onPressed: model.busy
                            ? null
                            : () => isolationActions.clean(context, area),
                        child: const Text('Revisar checklist de desinfección'),
                      ),
                  ],
                ),
              ),
            ),
          if (model.busy) const BrandProgressBar(),
          if (model.error != null)
            Text(
              model.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (model.alarmError != null)
            Text(
              model.alarmError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (widget.initialStayId != null &&
              !model.busy &&
              visibleStays.isEmpty)
            const Text(
              'La estancia del borrador no aparece en la hoja disponible. Revisa su estado y tus permisos antes de continuar.',
            ),
          const SizedBox(height: 16),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: day,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (date != null && mounted) setState(() => day = date);
                },
                icon: const Icon(VetIcons.calendar, size: 18),
                label: Text('Fecha: ${VetFormat.date(day)}'),
              ),
            ],
          ),
          Wrap(
            key: viewStart,
            runSpacing: 4,
            spacing: 8,
            children: [
              for (final option in const [
                (_HospitalView.board, 'Tablero de jaulas'),
                (_HospitalView.cards, 'Fichas por jaula'),
                (_HospitalView.hours, 'Paciente × hora'),
              ])
                glowChip(
                  ChoiceChip(
                    avatar: view == option.$1 ? null : Icon(
                      switch (option.$1) {
                        _HospitalView.board => Icons.grid_view_rounded,
                        _HospitalView.cards => Icons.badge_outlined,
                        _HospitalView.hours => Icons.schedule_rounded,
                      },
                      size: 16,
                    ),
                    label: Text(option.$2),
                    selected: view == option.$1,
                    onSelected: (_) => changeView(option.$1),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (boardStay != null) ...[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => changeView(_HospitalView.board),
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('Volver al tablero'),
              ),
            ),
            if (!visibleStays.any((stay) => stay.id == boardStay) &&
                !model.busy &&
                model.error == null)
              const Text('La estancia seleccionada ya no está disponible.'),
          ],
          if (visibleStays.isEmpty && !model.busy && model.error == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No hay estancias activas disponibles para esta selección.',
              ),
            ),
          if (view == _HospitalView.board) ...[
            if (!model.busy && model.error == null && visibleStays.isNotEmpty)
              CageBoard(
                stays: visibleStays.toList(),
                snapshot: model.snapshot,
                pending: pending,
                indicators: indicators,
                now: model.now(),
                onOpen: (stay) =>
                    changeView(_HospitalView.cards, stayId: stay.id),
              ),
          ] else if (view == _HospitalView.hours && hours.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Table(
                defaultColumnWidth: const FixedColumnWidth(300),
                border: TableBorder.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
                children: [
                  TableRow(
                    children: [
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text('Paciente / jaula'),
                      ),
                      for (final h in hours)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text('${h.toString().padLeft(2, '0')}:00'),
                        ),
                    ],
                  ),
                  for (final stay in visibleStays)
                    TableRow(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(
                            '${stay.patientName}\nJaula ${stay.cageLabel}'
                            '${model.snapshot.isolations.any((i) => i.stayId == stay.id && i.active) ? '\nAISLAMIENTO' : ''}'
                            '${model.snapshot.isolationAreas.any((a) => a.stayId == stay.id && !a.ready) ? '\nÁrea expuesta: desinfectar al desocupar' : ''}',
                          ),
                        ),
                        for (final h in hours)
                          Column(
                            children: [
                              for (final task in tasks.where(
                                (t) =>
                                    t.stayId == stay.id &&
                                    t.dueAt.toLocal().hour == h,
                              ))
                                taskCard(stay, task, compact: true),
                            ],
                          ),
                      ],
                    ),
                ],
              ),
            )
          else
            for (final stay in visibleStays.where(
              (stay) => boardStay == null || stay.id == boardStay,
            ))
              // Cada paciente internado abre con su franja de cabecera, como
              // las tarjetas de «Hospitalizacion» de las referencias: jaula
              // y nombre arriba, y debajo lo que ya se mostraba.
              NeuHeaderCard(
                key: ValueKey(stay.id),
                title: 'Jaula ${stay.cageLabel} · ${stay.patientName}',
                icon: staySpeciesIcon(stay),
                color: sectionAccent('Hospitalización'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      VetCard(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: 10,
                          children: [
                            _stayDetail(context, staySpeciesIcon(stay), 'Especie',
                                stay.species),
                            _stayDetail(context, VetIcons.calendarClock, 'Ingreso',
                                VetFormat.dateTimeFromIso(stay.admittedAt.toIso8601String())),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (!model.busy &&
                          model.error == null &&
                          pending.containsKey(stay.id))
                        taskSummary(context, pending[stay.id]!),
                      for (final isolation in model.snapshot.isolations.where(
                        (i) => i.stayId == stay.id && i.active,
                      ))
                        Card(
                          color: Theme.of(context).colorScheme.errorContainer,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'AISLAMIENTO · ${stay.patientName} · Jaula ${stay.cageLabel}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text.rich(TextSpan(children: [vetLabelSpan('Motivo', isolation.reason), const TextSpan(text: '\n'), vetLabelSpan('Referencia', isolation.reference)])),
                                Text.rich(vetLabelSpan('Indicó', '${isolation.changedBy} · ${isolation.changedAt.toLocal()}')),
                                if (model.isolationPermission(
                                  'hospital.isolation.handle',
                                ))
                                  TextButton(
                                    onPressed: model.busy
                                        ? null
                                        : () => isolationActions.enter(
                                            context,
                                            stay,
                                            isolation,
                                          ),
                                    child: const Text(
                                      'Registrar acceso a aislamiento',
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      if (model.snapshot.isolationAreas.any(
                        (a) => a.stayId == stay.id && !a.ready,
                      ))
                        const Text(
                          'Área expuesta: al desocupar quedará pendiente su desinfección, aunque se retire la bandera.',
                        ),
                      indicators(stay),
                      if (model.isolationPermission(
                        'hospital.isolation.manage',
                      ))
                        TextButton(
                          onPressed: model.busy
                              ? null
                              : () => isolationActions.set(
                                  context,
                                  stay,
                                  model.snapshot.isolations
                                      .where((i) => i.stayId == stay.id)
                                      .firstOrNull,
                                ),
                          child: Text(
                            model.snapshot.isolations.any(
                                  (i) => i.stayId == stay.id && i.active,
                                )
                                ? 'Revisar retiro de aislamiento'
                                : 'Indicar aislamiento',
                          ),
                        ),

                      if (widget.clinical != null)
                        TextButton.icon(
                          icon: const Icon(VetIcons.scale),
                          label: const Text('Peso diario'),
                          onPressed: model.busy
                              ? null
                              : () => Navigator.push(
                                  context,
                                  MaterialPageRoute<void>(
                                    builder: (_) => HospitalWeightScreen(
                                      clinical: widget.clinical!,
                                      hospital: widget.repository,
                                      member: widget.member,
                                      stay: stay,
                                      onCalculate: widget.onCalculateWeight,
                                      contextIsCurrent: () =>
                                          widget.contextIsCurrent?.call(
                                            widget.member,
                                          ) ??
                                          true,
                                    ),
                                  ),
                                ),
                        ),
                      if (model.snapshot.automationEnabled &&
                          widget.repository is HospitalAutomationRepository)
                        TextButton.icon(
                          icon: const Icon(VetIcons.clipboardList),
                          onPressed: model.busy
                              ? null
                              : () => automation(stay.id),
                          label: const Text('Órdenes diarias de este paciente'),
                        ),
                      if (widget.onOpenForms != null)
                        TextButton.icon(
                          icon: const Icon(VetIcons.documentCheck),
                          label: const Text('Formatos del paciente'),
                          onPressed: model.busy
                              ? null
                              : () => widget.onOpenForms!(
                                  VetPatient.read({
                                    'id': stay.patientId,
                                    'clinic_id': stay.clinicId,
                                    'name': stay.patientName,
                                    'species': stay.species,
                                  }),
                                ),
                        ),
                      if (widget.patients is PatientContactRepository &&
                          [
                            ClinicRole.admin,
                            ClinicRole.mvz,
                            ClinicRole.recepcion,
                          ].contains(widget.member.role))
                        ExpansionTile(
                          leading: const Icon(VetIcons.userPaw),
                          title: const Text('Contacto del tutor'),
                          children: [
                            PatientContactPanel(
                              key: ValueKey(
                                'hospital-contact:${widget.member.userId}:${widget.member.clinicId}:${stay.patientId}',
                              ),
                              repository:
                                  widget.patients as PatientContactRepository,
                              clinic: widget.member.clinicId,
                              patient: stay.patientId,
                              patientName: stay.patientName,
                              onSaved: () => model.refresh(),
                            ),
                          ],
                        ),
                      if (model.snapshot.cageChanges &&
                          widget.repository is HospitalLocationRepository)
                        Wrap(
                          children: [
                            if (model.canMoveCage)
                              TextButton.icon(
                                icon: const Icon(VetIcons.homePaw),
                                onPressed: model.busy
                                    ? null
                                    : () => moveCage(stay),
                                label: const Text('Cambiar jaula'),
                              ),
                            TextButton.icon(
                              icon: const Icon(VetIcons.clock),
                              onPressed: model.busy
                                  ? null
                                  : () => cageHistory(stay),
                              label: const Text('Historial de ubicación'),
                            ),
                          ],
                        ),
                      if (model.canSchedule || model.canDischarge)
                        Wrap(
                          spacing: 8,
                          children: [
                            if (model.canSchedule &&
                                (!model.snapshot.typedReviews ||
                                    widget.repository
                                        is HospitalReviewRepository))
                              TextButton(
                                onPressed: model.busy
                                    ? null
                                    : () => prescribe(stay),
                                child: Text(
                                  model.snapshot.typedReviews
                                      ? 'Programar revisión'
                                      : 'Añadir tratamiento / revisión',
                                ),
                              ),
                            if (model.canScheduleCare)
                              PopupMenuButton<HospitalCareKind>(
                                enabled: !model.busy,
                                tooltip: 'Programar cuidados',
                                onSelected: (kind) => scheduleCare(stay, kind),
                                itemBuilder: (_) => [
                                  for (final kind in HospitalCareKind.values)
                                    PopupMenuItem(
                                      value: kind,
                                      child: Text(kind.title),
                                    ),
                                ],
                                child: const Padding(
                                  padding: EdgeInsets.all(12),
                                  child: Text('Alimentación y catéter'),
                                ),
                              ),
                            if (model.canDischarge)
                              TextButton(
                                onPressed: model.busy
                                    ? null
                                    : () => reviewDischarge(stay),
                                child: const Text('Registrar alta'),
                              ),
                          ],
                        ),
                      if (!tasks.any((t) => t.stayId == stay.id))
                        const Text('Sin tratamientos en la fecha elegida.'),
                      for (final task in tasks.where(
                        (t) => t.stayId == stay.id,
                      ))
                        taskCard(stay, task),
                    ],
                  ),
                ),
              ),
        ],
      );
    },
  );
}

Widget _stayDetail(
  BuildContext context,
  IconData icon,
  String label,
  String value,
) => Row(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Icon(icon, size: 17, color: Theme.of(context).colorScheme.onSurfaceVariant),
    const SizedBox(width: 8),
    Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelSmall),
          Text(value, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    ),
  ],
);
