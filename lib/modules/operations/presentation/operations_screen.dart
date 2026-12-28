import '../../../core/widgets/neu_depth_action.dart';
import '../../../core/widgets/brand_progress.dart';
import '../../../core/widgets/glass_surface.dart';
import '../../../core/widgets/species_icons.dart';
import '../domain/appointment_draft.dart';
import '../../patients/presentation/patient_catalog.dart'
    show patientSearchText;
import '../../../core/widgets/glow_period_selector.dart';
import '../domain/booking_calendar.dart';
import 'appointment_booking_panel.dart';
import 'appointment_calendar.dart';
import '../../../core/widgets/app_heading_scope.dart';
import '../../../core/widgets/accent_glow.dart';
import 'staff_medical_screen.dart';
import '../domain/service_catalog.dart';
import '../../ai/domain/ai_repository.dart';
import 'appointment_message_screen.dart';
import 'appointment_links_panel.dart';
import 'appointment_care_panel.dart';
import '../domain/appointment_care.dart';
import 'appointment_summary.dart';
import 'commission_panel.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_theme.dart';
import '../../../core/widgets/contrast.dart';
import '../../../core/widgets/workspace_panel.dart';
import '../../../vet_ui/vet_format.dart';
import '../../auth/domain/staff_labels.dart';
import 'appointment_patient_picker.dart';
import '../../backup/domain/backup_archive.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import '../../inventory/domain/inventory_models.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../auth/domain/clinic_membership.dart';
import '../../prescribing/presentation/rx_entry_screen.dart';
import '../../patients/presentation/patient_view_model.dart'
    show newOperationId;
import '../domain/operations_repository.dart';
import 'operations_view_model.dart';
import '../../../vet_ui/vet_icons.dart';

class OperationsScreen extends StatefulWidget {
  const OperationsScreen({
    super.key,
    required this.repository,
    required this.member,
    this.onOpenPatient,
    this.onOpenDuty,
    this.onNavigate,
    this.canOpenInventory = false,
    this.canOpenSales = false,
    this.initialSection = 'appointments',
    this.initialPatientId,
    this.initialSearch = '',
    this.initialDay,
    this.initialAppointment,
    this.prepareReminder = false,
    this.ai,
  });
  final Future<void> Function(String)? onOpenPatient;
  final VoidCallback? onOpenDuty;
  final String? initialPatientId;
  final String initialSearch;
  final DateTime? initialDay;
  final AppointmentDraft? initialAppointment;
  final bool prepareReminder;
  final ValueChanged<String>? onNavigate;
  final bool canOpenInventory, canOpenSales;
  final OperationsRepository repository;
  final String initialSection;
  final ClinicMembership member;
  final AiRepository? ai;
  @override
  State<OperationsScreen> createState() => _OperationsScreenState();
}

class _OperationsScreenState extends State<OperationsScreen>
    with WidgetsBindingObserver {
  late final model = OperationsViewModel(
    widget.repository,
    widget.member.clinicId,
  );
  String section = 'appointments', filter = 'pendientes';
  DateTime? calendarDay;

  bool calendarOpen = false;
  bool filtersOpen = false;

  void chooseDay(DateTime date) => setState(() {
    calendarDay = date;
    period = null;
    careDay = false;
  });

  List<Map<String, dynamic>> get calendarRows {
    final multiple = professionalIds.length >= 2;
    return patientAppointments.where((a) =>
        (widget.initialPatientId == null || a['patient_id'] == widget.initialPatientId) &&
        (filterProfessional == null || !multiple || a['professional_id'] == filterProfessional),
    ).toList();
  }

  Widget weekStrip(BuildContext context) {
    final booked = <DateTime>{};
    for (final row in calendarRows) {
      if (row['state'] == 'cancelado') continue;
      final start = DateTime.tryParse('${row['starts_at']}')?.toLocal();
      if (start != null) booked.add(DateUtils.dateOnly(start));
    }
    final today = DateTime.now();
    final anchor = calendarDay ?? today;
    final first = DateTime(
      anchor.year,
      anchor.month,
      anchor.day - anchor.weekday + 1,
    );
    const months = [
      'Enero',
      'Febrero',
      'Marzo',
      'Abril',
      'Mayo',
      'Junio',
      'Julio',
      'Agosto',
      'Septiembre',
      'Octubre',
      'Noviembre',
      'Diciembre',
    ];
    final colors = Theme.of(context).colorScheme;
    return GlassSurface(
      padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '${months[anchor.month - 1]} ${anchor.year}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                TextButton(
                  onPressed: () => chooseDay(DateUtils.dateOnly(today)),
                  child: const Text('Hoy'),
                ),
                VetSurfaceAction(
                  icon: calendarOpen
                      ? Icons.expand_less
                      : Icons.calendar_month_outlined,
                  onPressed: () => setState(() => calendarOpen = !calendarOpen),
                  label: 'Calendario',
                  accent: VetColors.violet,
                ),
              ],
            ),
          ),
          LayoutBuilder(
            builder: (context, bounds) {
              final split =
                  bounds.maxWidth < 252 ||
                  MediaQuery.textScalerOf(context).scale(14) > 20;
              return Wrap(
                alignment: WrapAlignment.center,
                runSpacing: 4,
                children: [
                  for (var i = 0; i < 7; i++)
                    SizedBox(
                      width: bounds.maxWidth / (split ? 4 : 7),
                      child: dayButton(
                        context,
                        DateTime(first.year, first.month, first.day + i),
                        today,
                        colors,
                        booked.contains(DateTime(first.year, first.month, first.day + i)),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget dayButton(
    BuildContext context,
    DateTime date,
    DateTime today,
    ColorScheme colors,
    bool booked,
  ) {
    final selected = DateUtils.isSameDay(date, calendarDay);
    final current = DateUtils.isSameDay(date, today);
    final vivid = Theme.of(context).extension<WorkspaceStyle>()?.neumorphic == true &&
        !MediaQuery.highContrastOf(context);
    final fill = colors.primary;
    final ink = selected ? readableOn(colors.onPrimary, fill) : colors.onSurface;
    return Semantics(
      selected: selected,
      label: [
        MaterialLocalizations.of(context).formatFullDate(date),
        if (current) 'hoy',
        if (booked) 'con citas',
      ].join(', '),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: AccentGlow(
          color: fill,
          enabled: selected,
          radius: 14,
          emphasis: vivid ? .85 : .75,
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 56),
              padding: const EdgeInsets.symmetric(vertical: 6),
              backgroundColor: selected ? fill : Colors.transparent,
              foregroundColor: ink,
              side: current
                  ? BorderSide(color: selected ? ink : colors.primary, width: 1.5)
                  : null,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ).copyWith(
              backgroundBuilder: vivid && selected
                  ? (context, states, child) => DecoratedBox(
                      decoration: selectedDayFinish(colors, 14),
                      child: child,
                    )
                  : null,
            ),
            onPressed: () => chooseDay(date),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'LMXJVSD'[date.weekday - 1],
                  style: TextStyle(fontSize: 12, color: ink),
                ),
                Text(
                  '${date.day}',
                  style: TextStyle(fontWeight: FontWeight.w800, color: ink),
                ),
                const SizedBox(height: 2),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: !booked ? Colors.transparent : selected ? ink : colors.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  late AppointmentDraft? proposal = widget.initialAppointment;
  late bool preparingReminder = widget.prepareReminder;
  bool get canBook =>
      model.data.isNotEmpty &&
      !model.busy &&
      model.error == null &&
      (!model.explicitPermissions || model.allowed('appointment.manage'));
  String patientFilter = '';
  ViewPeriod? period;
  DateTime commissionMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
  );
  bool careDay = true;
  bool get careEnabled =>
      widget.repository is AppointmentCareRepository &&
      model.careWindow != null;
  String? appointmentState;
  String? filterProfessional;
  List<Map<String, dynamic>> get patientAppointments {
    final all = model.rows('appointments');
    final query = patientSearchText(patientFilter);
    if (query.isEmpty) return all;
    return all
        .where(
          (row) =>
              patientSearchText('${row['patient_name'] ?? ''}').contains(query),
        )
        .toList();
  }

  List<Map<String, dynamic>> get visibleAppointments {
    // CodeRabbit, PR #146, linea 91: professionalIds se recalculaba por
    // cada cita dentro del predicado; se calcula una sola vez por llamada.
    final multipleProfessionals = professionalIds.length >= 2;
    final rows = patientAppointments
        .where(
          (a) =>
              (!careEnabled ||
                  !careDay ||
                  (model.careWindow != null &&
                      inCareQueue(
                        a,
                        DateTime.parse(
                          model.careWindow!['day_start'] as String,
                        ),
                        DateTime.parse(model.careWindow!['day_end'] as String),
                      ))) &&
              (widget.initialPatientId == null ||
                  a['patient_id'] == widget.initialPatientId) &&
              (appointmentState == null || a['state'] == appointmentState) &&
              (period == null ||
                  period!.includes(
                    DateTime.parse(a['starts_at'] as String).toLocal(),
                    DateTime.now(),
                  )) &&
              (filterProfessional == null ||
                  !multipleProfessionals ||
                  a['professional_id'] == filterProfessional) &&
              (calendarDay == null ||
                  DateUtils.isSameDay(
                    DateTime.parse(a['starts_at'] as String).toLocal(),
                    calendarDay,
                  )),
        )
        .toList();
    rows.sort(
      (a, b) => DateTime.parse(
        a['starts_at'] as String,
      ).compareTo(DateTime.parse(b['starts_at'] as String)),
    );
    return rows;
  }

  bool get admin => widget.member.role == ClinicRole.admin;

  // Profesionales con citas. El filtro por responsable solo existe si hay
  // 2 o más; con uno solo no filtra nada (Octopus Review, PR #111: el filtro
  // quedaba activo en silencio cuando su menú se ocultaba).
  Set<String> get professionalIds {
    final ids = <String>{};
    for (final a in model.rows('appointments')) {
      final id = a['professional_id'];
      if (id is String && id.isNotEmpty) ids.add(id);
    }
    return ids;
  }

  // Filtro por responsable: solo aparece si hay 2 o más profesionales
  // con citas. "Todos" no filtra.
  Widget _professionalFilter() {
    final ids = professionalIds;
    if (ids.length < 2) {
      // El filtro quedó activo de cuando había 2+ profesionales: se limpia
      // para que no siga filtrando en silencio sin menú visible. Se hace
      // fuera del build (post-frame) para no llamar a setState construyendo.
      if (filterProfessional != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          if (filterProfessional != null && professionalIds.length < 2) {
            setState(() => filterProfessional = null);
          }
        });
      }
      return const SizedBox.shrink();
    }
    final options = {...ids, ?filterProfessional};
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: DropdownButtonFormField<String?>(
        initialValue: filterProfessional,
        decoration: const InputDecoration(labelText: 'Responsable'),
        items: [
          const DropdownMenuItem<String?>(
            value: null,
            child: Text('Todos los responsables'),
          ),
          for (final id in options)
            DropdownMenuItem<String?>(
              value: id,
              child: Text(responsibleName(id)),
            ),
        ],
        onChanged: (value) => setState(() => filterProfessional = value),
      ),
    );
  }

  int? supplierVisitDays(Map<String, dynamic> supplier) {
    final visit = DateTime.tryParse('${supplier['visit_on'] ?? ''}');
    if (visit == null) return null;
    final now = DateTime.now();
    return DateTime(
      visit.year,
      visit.month,
      visit.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;
  }

  bool canWrite(String permission, {required bool legacy}) =>
      model.explicitPermissions ? model.allowed(permission) : legacy;
  String sectionTitle(String value) => switch (value) {
    'appointments' => 'Agenda y citas',
    'services' => 'Servicios',
    'tasks' => 'Pendientes del equipo',
    'messages' => 'Mensajes del equipo',
    'notices' => 'Anuncios y avisos',
    'private_messages' => 'Mensajes privados',
    'suppliers' => 'Proveedores',
    'acts' => 'Servicios realizados',
    _ => 'Operación de clínica',
  };
  String sectionPermission(String value) {
    if (model.sectionReason(value) == 'clinic_plan_required') {
      return 'el plan de la clínica para las herramientas de equipo';
    }
    return switch (value) {
      'appointments' => 'appointment.read o appointment.manage',
      'services' => 'service.read o service.manage',
      'tasks' ||
      'messages' ||
      'notices' ||
      'private_messages' => 'team.read o team.manage',
      'suppliers' => 'supplier.read o supplier.manage',
      'acts' => 'service.act.read o service.act.record',
      _ => 'permiso de operación',
    };
  }

  Map<String, String> get people => {
    for (final p in model.rows('members'))
      p['user_id'] as String: staffLabel(
        p['user_id'] as String,
        model.rows('people'),
        role: p['role'] as String,
      ),
  };
  String get activeSection =>
      model.explicitPermissions && !model.sectionAllowed(section)
      ? 'blocked'
      : section;
  String person(String id) => staffLabel(id, model.rows('people'));

  String responsibleName(String? id) => appointmentResponsibleLabel(
    id,
    model.rows('members'),
    model.rows('people'),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    section = widget.initialSection;
    patientFilter = widget.initialSearch;
    calendarDay = widget.initialDay;
    if (calendarDay != null || patientFilter.isNotEmpty) careDay = false;
    model.load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      model.load();
    } else {
      model.suspend();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    model.dispose();
    super.dispose();
  }

  Future<void> reminderWithAi(
    Map<String, dynamic> appointment, {
    bool local = false,
  }) async {
    if (widget.repository is! ServiceContactRepository) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => AppointmentMessageScreen(
          repository: widget.repository as ServiceContactRepository,
          member: widget.member,
          appointment: appointment['id'] as String,
          localReminder: local,
          ai: widget.ai,
        ),
      ),
    );
  }

  Future<void> form(
    String title,
    String action,
    List<RxField> fields, {
    Map<String, dynamic> initial = const {},
    ValueChanged<Map<String, dynamic>>? onSaved,
  }) async {
    Map<String, dynamic>? saved;
    final ok = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => RxEntryScreen(
          title: title,
          fields: fields,
          initial: initial,
          reviewText:
              action == 'appointment' || action == 'appointment_reschedule'
              ? 'Puedes indicar un fin previsto o dejarlo vacío: sin fin se reserva una hora en agenda. El cierre del servicio siempre es manual.'
              : null,
          submit: (d, op) async {
            if (action == 'appointment' || action == 'appointment_reschedule') {
              if (onSaved != null && (!mounted || !canBook)) {
                throw const FormatException(
                  'Actualiza los permisos de Agenda.',
                );
              }
              validateAppointmentTimes(d);
            }
            try {
              final payload = Map<String, dynamic>.from(d);
              if (action == 'appointment' && payload['kind'] == 'cirugia') {
                final surgeryType = '${payload.remove('surgery_type') ?? ''}'
                    .trim();
                if (surgeryType.isNotEmpty) {
                  final notes = '${payload['notes'] ?? ''}'.trim();
                  payload['notes'] = [
                    if (notes.isNotEmpty) notes,
                    'Tipo de cirugía: $surgeryType',
                  ].join('\n');
                }
              }
              await widget.repository.write(
                widget.member.clinicId,
                action,
                payload,
                op,
              );
              saved = payload;
            } catch (e) {
              throw FormatException(operationError(e));
            }
          },
        ),
      ),
    );
    if (ok == true && mounted) {
      if (saved != null) onSaved?.call(saved!);
      await model.load();
    }
  }

  Future<void> supplierForm([Map<String, dynamic>? supplier]) => form(
    supplier == null ? 'Agregar proveedor' : 'Editar proveedor',
    'supplier',
    const [
      RxField('name', 'Nombre del proveedor', required: true),
      RxField(
        'kind',
        'Tipo de proveedor',
        type: 'select',
        required: true,
        options: {
          'farmacia': 'Farmacia y medicamentos',
          'alimentos': 'Alimentos',
          'material': 'Material e insumos',
          'laboratorio': 'Laboratorio',
          'equipo': 'Equipo',
          'estetica': 'Estética',
          'servicios': 'Servicios',
          'otro': 'Otro',
        },
      ),
      RxField('phone', 'Teléfono (opcional)'),
      RxField('whatsapp', 'WhatsApp (opcional)'),
      RxField('email', 'Correo (opcional)'),
      RxField('balance', 'Adeudo pendiente MXN (registro manual)'),
      RxField('visit_on', 'Próxima visita programada', type: 'local_date'),
      RxField('notes', 'Notas'),
    ],
    initial: supplier == null
        ? const {'kind': 'otro', 'balance': '0'}
        : {
            'id': supplier['id'],
            'name': supplier['name'],
            'kind': supplier['kind'] ?? 'otro',
            'phone': supplier['phone'] ?? '',
            'whatsapp': supplier['whatsapp'] ?? '',
            'email': supplier['email'] ?? '',
            'balance': '${supplier['balance'] ?? 0}',
            'visit_on': supplier['visit_on'] ?? '',
            'notes': supplier['notes'] ?? '',
          },
  );

  Future<void> archiveSupplier(Map<String, dynamic> supplier) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Eliminar proveedor'),
        content: Text(
          'Se archivará ${supplier['name']} y dejará de aparecer en la lista. Sus referencias anteriores se conservarán.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Archivar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.repository.write(widget.member.clinicId, 'supplier', {
        'id': supplier['id'],
        'archive': true,
      }, newOperationId());
      if (mounted) await model.load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(operationError(e))));
      }
    }
  }

  Future<void> openPatient(String id) async {
    await widget.onOpenPatient?.call(id);
    if (mounted) await model.load();
  }

  Future<void> confirmAppointmentState(
    Map<String, dynamic> appointment,
    String state,
  ) async {
    final label = switch (state) {
      'en_atencion' => 'iniciar la atención',
      'listo' => 'marcar el servicio como listo',
      'entregado' => 'marcar la entrega',
      'cancelado' => 'cancelar la cita',
      _ => 'actualizar la cita',
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirmar actualización'),
        content: Text('¿Quieres $label de ${appointment['patient_name']}?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await form(
      'Actualizar cita',
      'appointment_state',
      state == 'cancelado'
          ? const [RxField('reason', 'Motivo de cancelación', required: true)]
          : const [],
      initial: {
        'id': appointment['id'],
        'version': appointment['version'],
        'state': state,
      },
    );
  }

  Future<void> newAppointment([AppointmentDraft? draft]) async {
    if (draft != null && !canBook) return;
    Map<String, dynamic> patient = {};
    if ((model.explicitPermissions
            ? model.allowed('patient.read')
            : widget.member.role != ClinicRole.estilista) &&
        widget.repository is AppointmentPatientRepository) {
      final selected = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
          builder: (_) => AppointmentPatientPicker(
            repository: widget.repository as AppointmentPatientRepository,
            initialQuery: draft?.name ?? '',
            clinic: widget.member.clinicId,
          ),
        ),
      );
      if (selected == null || !mounted) return;
      if (draft != null && !canBook) return;
      patient = selected;
    }
    await form(
      patient.isEmpty
          ? 'Nueva cita sin expediente'
          : 'Cita para ${patient['name']}',
      'appointment',
      [
        if (patient.isEmpty)
          const RxField('patient_name', 'Paciente', required: true),
        if (patient.isEmpty)
          const RxField('species', 'Especie', required: true),
        const RxField(
          'kind',
          'Tipo',
          type: 'select',
          options: {
            'consulta': 'Consulta',
            'seguimiento': 'Seguimiento',
            'estetica': 'Estética / baño / peluquería',
            'cirugia': 'Cirugía',
            'analisis': 'Análisis / toma de muestras',
            'hospital_visita': 'Visita de hospitalizado',
            'vacunacion': 'Vacunación / desparasitación',
            'entrega': 'Entrega / alta',
            'visita_campo': 'Visita a campo o granja',
            'otro': 'Otro servicio',
          },
          required: true,
        ),
        const RxField('surgery_type', 'Tipo de cirugía (si aplica)'),
        RxField(
          'professional_id',
          model.explicitPermissions ? 'Integrante asignado' : 'Profesional',
          type: 'select',
          options: people,
          required: true,
        ),
        const RxField(
          'starts_at',
          'Inicio',
          type: 'local_instant',
          required: true,
        ),
        const RxField(
          'ends_at',
          'Fin previsto (opcional)',
          type: 'local_instant',
        ),
        const RxField('notes', 'Observaciones'),
      ],
      initial: {
        if (patient.isNotEmpty) ...{
          'patient_id': patient['id'],
          'patient_name': patient['name'],
          'species': patient['species'],
        } else if (draft != null && draft.name.isNotEmpty)
          'patient_name': draft.name,
        'kind': ?draft?.kind,
        'notes': ?draft?.notes,
        if (draft?.start case final time?)
          'starts_at': time.toUtc().toIso8601String(),
      },
      onSaved: draft == null
          ? null
          : (data) => setState(() {
              proposal = null;
              preparingReminder = draft.reminder;
              patientFilter = data['patient_name'] as String? ?? '';
              calendarDay = DateTime.tryParse(
                '${data['starts_at']}',
              )?.toLocal();
              appointmentState = null;
              filterProfessional = null;
              period = null;
              careDay = false;
            }),
    );
  }

  Future<void> medical() async {
    final repository = widget.repository;
    if (repository is! StaffMedicalRepository) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'La ficha privada requiere la versión actualizada del servicio.',
          ),
        ),
      );
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StaffMedicalScreen(
          repository: repository as StaffMedicalRepository,
          member: widget.member,
        ),
      ),
    );
  }

  Widget sectionPicker(BuildContext context) {
    final sections = {
      for (final entry in {
        'appointments': 'Agenda y citas',
        'services': 'Servicios',
        if (!widget.member.isPersonal) 'tasks': 'Pendientes',
        if (!widget.member.isPersonal) 'notices': 'Avisos',
        if (!widget.member.isPersonal) 'messages': 'Grupo',
        if (!widget.member.isPersonal) 'private_messages': 'Privados',
        'acts': 'Desempeño',
      }.entries)
        if (!model.explicitPermissions || model.sectionAllowed(entry.key))
          entry.key: entry.value,
    };
    if (sections.isEmpty) return const SizedBox.shrink();
    if (sections.length > 1 &&
        (MediaQuery.sizeOf(context).width < 650 ||
            MediaQuery.textScalerOf(context).scale(14) > 20)) {
      return PopupMenuButton<String>(
        tooltip: 'Cambiar sección',
        initialValue: sections.containsKey(section) ? section : null,
        onSelected: (value) => setState(() => section = value),
        itemBuilder: (_) => [
          for (final entry in sections.entries)
            PopupMenuItem(value: entry.key, child: Text(entry.value)),
        ],
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: .09),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  sections[section] ?? 'Secciones',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              const Icon(Icons.expand_more_rounded),
            ],
          ),
        ),
      );
    }
    return Wrap(
      spacing: 6,
      children: [
        for (final entry in sections.entries)
          glowChip(
            ChoiceChip(
              label: Text(entry.value),
              selected: section == entry.key,
              onSelected: (_) => setState(() => section = entry.key),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => _content(context),
  );

  Widget _content(BuildContext context) {
    final appointments = activeSection == 'appointments'
        ? visibleAppointments
        : const <Map<String, dynamic>>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPageHeading(
          title: sectionTitle(
            activeSection == 'blocked' ? section : activeSection,
          ),
          screens: {
            switch (activeSection == 'blocked' ? section : activeSection) {
              'appointments' => 'Agenda',
              'messages' => 'Equipo y avisos',
              final value => sectionTitle(value),
            },
          },
        ),
        Text(
          'La agenda y los servicios no autorizan procedimientos ni sustituyen el registro clínico.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              sectionPicker(context),
              Wrap(
                children: [
                  if (widget.onOpenDuty != null && !widget.member.isPersonal)
                    IconButton(
                      onPressed: widget.onOpenDuty,
                      icon: const Icon(VetIcons.clock),
                      tooltip: 'Horarios, faltas y coberturas',
                    ),
                  IconButton(
                    onPressed: model.busy
                        ? null
                        : () => form(
                            'Mi nombre visible en la clínica',
                            'display_name',
                            const [
                              RxField(
                                'name',
                                'Nombre que verán los integrantes de esta clínica',
                                required: true,
                              ),
                            ],
                            initial: {
                              'name':
                                  model
                                      .rows('people')
                                      .where(
                                        (p) =>
                                            p['user_id'] ==
                                            widget.member.userId,
                                      )
                                      .firstOrNull?['display_name'] ??
                                  '',
                            },
                          ),
                    tooltip: 'Mi nombre en el equipo',
                    icon: const Icon(Icons.badge_outlined),
                  ),
                  if (!model.explicitPermissions)
                    IconButton(
                      onPressed: model.busy ? null : medical,
                      tooltip: 'Ficha médica privada',
                      icon: const Icon(Icons.medical_information_outlined),
                    ),
                  IconButton(
                    tooltip: 'Actualizar registros',
                    onPressed: model.busy ? null : model.load,
                    icon: const Icon(VetIcons.refresh),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (model.busy) const BrandProgressBar(),
        if (model.error != null)
          Text(
            model.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (activeSection == 'blocked')
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Esta sección no está habilitada para tu cuenta.'),
                  const SizedBox(height: 8),
                  Text(
                    'El acceso requiere ${sectionPermission(section)}. Pide a una persona administradora de la clínica que revise “Permisos y habilitación”.',
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: model.busy ? null : model.load,
                    icon: const Icon(VetIcons.refresh),
                    label: const Text('Actualizar permisos'),
                  ),
                ],
              ),
            ),
          ),
        if (activeSection == 'appointments') ...[
          if (model.linksError != null) Text(model.linksError!),
          if (proposal case final draft?)
            VetCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Borrador de cita',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(draft.name.isEmpty ? 'Elige el paciente' : draft.name),
                  Text(
                    draft.start == null
                        ? 'Elige fecha y hora al revisar'
                        : '${VetFormat.dateTimeFromIso(draft.start!.toIso8601String())} · hora local',
                  ),
                  if (draft.reminder)
                    const Text(
                      'Después de guardar, elige la cita para preparar el recordatorio.',
                    ),
                  if (!model.busy && !canBook)
                    const Text(
                      'Revisa la conexión y tus permisos para agendar.',
                    ),
                  Wrap(
                    children: [
                      FilledButton(
                        onPressed: canBook ? () => newAppointment(draft) : null,
                        child: const Text('Revisar cita'),
                      ),
                      TextButton(
                        onPressed: () => setState(() => proposal = null),
                        child: const Text('Descartar'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          if (preparingReminder)
            VetCard(
              child: Column(
                children: [
                  Text(
                    widget.repository is ServiceContactRepository
                        ? 'Elige una cita vigente con expediente para revisar el mensaje. No se enviará automáticamente.'
                        : 'Los mensajes de atención no están disponibles en esta conexión.',
                  ),
                  TextButton(
                    onPressed: () => setState(() => preparingReminder = false),
                    child: const Text('Cerrar recordatorio'),
                  ),
                ],
              ),
            ),
          if (!model.busy && model.error == null) weekStrip(context),
          if (calendarOpen && !model.busy && model.error == null) ...[
            if (widget.repository is AppointmentBookingRepository)
              AppointmentBookingPanel(
                repository: widget.repository as AppointmentBookingRepository,
                clinic: widget.member.clinicId,
                people: people,
                appointments: model.rows('appointments'),
                selectedDay: calendarDay,
                onDateChanged: chooseDay,
              )
            else
              AppointmentCalendar(
                selectedDay: calendarDay,
                unavailable: model.busy || model.error != null,
                appointments: calendarRows,
                firstDate: DateTime.now().subtract(const Duration(days: 90)),
                lastDate: DateTime(DateTime.now().year + 5, 12, 31),
                onDateChanged: chooseDay,
              ),
            TextButton(
              onPressed: () => setState(() {
                calendarDay = null;
                patientFilter = '';
                period = null;
                careDay = false;
              }),
              child: const Text('Mostrar todas las citas'),
            ),
          ],
          if (!calendarOpen) const SizedBox(height: 8),
          if (proposal == null)
            NeuDepthAction(
              label: const Text('Agendar cita'),
              icon: const Icon(VetIcons.add),
              onPressed:
                  model.busy ||
                      (model.explicitPermissions &&
                          !model.allowed('appointment.manage'))
                  ? null
                  : newAppointment,
            ),
          if (patientFilter.isNotEmpty || calendarDay != null)
            Wrap(
              spacing: 8,
              children: [
                if (patientFilter.isNotEmpty)
                  InputChip(
                    label: Text(
                      'Citas de $patientFilter',
                      overflow: TextOverflow.ellipsis,
                    ),
                    onDeleted: () => setState(() => patientFilter = ''),
                  ),
                if (calendarDay != null)
                  InputChip(
                    label: Text(
                      'Día local · ${VetFormat.date(calendarDay!)}',
                    ),
                    onDeleted: () => setState(() => calendarDay = null),
                  ),
              ],
            ),
          if (widget.initialPatientId != null)
            const Text('Atenciones del paciente seleccionado en Pacientes.'),
          if (!model.busy && model.error == null)
            AppointmentSummary(
              rows: patientAppointments,
              expanded: filtersOpen,
              additionalFilters: period != null || filterProfessional != null,
              onToggle: () => setState(() => filtersOpen = !filtersOpen),
              selectedState: appointmentState,
              onStateChanged: (value) =>
                  setState(() => appointmentState = value),
            ),
          if (filtersOpen) ...[
            if (!model.busy && model.error == null) _professionalFilter(),
            GlowPeriodSelector(
              value: period,
              allowAll: true,
              onChanged: (value) => setState(() {
                period = value;
                calendarDay = null;
                if (value != null) careDay = false;
              }),
            ),
          ],
          if (careEnabled) ...[
            glowChip(
              FilterChip(
                label: const Text('Atención del día y pendientes anteriores'),
                selected: careDay,
                onSelected: (value) => setState(() {
                  careDay = value;
                  if (value) {
                    calendarDay = null;
                    period = null;
                  }
                }),
              ),
            ),
            if (model.careWindow != null && careDay)
              Text(
                '${VetFormat.dateFromIso(model.careWindow!['day'])} · ${VetFormat.timezone(model.careWindow!['timezone'] as String?)} · ${VetFormat.plural(appointments.length, 'cita', 'citas')}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            const SizedBox(height: 14),
          ],
          // Do not hide the failure message when care mode falls back.
          if (model.careError != null) Text(model.careError!),
          if (!model.busy && model.error == null && appointments.isEmpty)
            VetCard(
              child: Row(
                children: [
                  const Icon(Icons.event_available_outlined),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      appointmentState != null
                          ? 'No hay citas con ese estado para la selección actual.'
                          : patientFilter.isNotEmpty
                          ? 'No hay citas que coincidan con el filtro.'
                          : calendarDay == null
                          ? 'No hay citas registradas.'
                          : 'No hay citas para el día seleccionado.',
                    ),
                  ),
                ],
              ),
            ),
          for (final a in appointments)
            AppointmentTimelineEntry(
              key: a['id'] == null ? null : ValueKey(a['id']),
              appointment: a,
              child: VetCard(
                padding: EdgeInsets.zero,
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  onTap:
                      a['patient_id'] != null &&
                          widget.onOpenPatient != null &&
                          (!model.explicitPermissions ||
                              model.allowed('patient.read'))
                      ? () => openPatient(a['patient_id'] as String)
                      : null,
                  title: Text(
                    a['patient_name'] as String? ?? 'Sin nombre',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if ((a['patient_species'] ?? a['species'])
                              case final String species)
                            if (species.trim().isNotEmpty)
                              Tooltip(
                                message: species,
                                child: VetIconBox(
                                  icon: indicatedSpeciesIcons([species]).firstOrNull?.$2 ??
                                      VetIcons.paw,
                                  accent: VetColors.brandAqua,
                                  size: 30,
                                  softGlyphGlow: true,
                                ),
                              ),
                          Text(appointmentKindLabel(a['kind'])),
                        ],
                      ),
                      if (a['patient_id'] != null)
                        Text(
                          'Vinculado al expediente',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      AppointmentDetails(
                        appointment: a,
                        stateLabel: appointmentStateLabel(a['state'] as String),
                      ),
                      Text(
                        'Responsable: ${responsibleName(a['professional_id'] as String?)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (preparingReminder &&
                          widget.repository is ServiceContactRepository &&
                          a['patient_id'] != null &&
                          a['state'] == 'agendado' &&
                          DateTime.parse(
                            a['starts_at'] as String,
                          ).isAfter(DateTime.now()) &&
                          !model.busy &&
                          model.error == null)
                        TextButton(
                          onPressed: () => reminderWithAi(a, local: true),
                          child: const Text('Revisar recordatorio'),
                        ),
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: const EdgeInsets.only(bottom: 8),
                        title: Text(
                          'Atención y detalles',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        children: [
                          if (widget.repository is ServiceContactRepository)
                            TextButton.icon(
                              onPressed: () => reminderWithAi(a),
                              icon: const Icon(VetIcons.sparkles),
                              label: const Text('Recordatorio y seguimiento'),
                            ),
                          if (a['patient_id'] != null &&
                              widget.onOpenPatient != null &&
                              (!model.explicitPermissions ||
                                  model.allowed('patient.read')))
                            TextButton.icon(
                              icon: const Icon(VetIcons.folder),
                              label: const Text('Abrir expediente'),
                              onPressed: () =>
                                  openPatient(a['patient_id'] as String),
                            ),
                          if (careEnabled)
                            AppointmentCarePanel(
                              key: ValueKey(
                                'care-${widget.member.userId}-${widget.member.clinicId}-${a['id']}-${a['version']}',
                              ),
                              appointment: a,
                              data: model.care[a['id']],
                              repository:
                                  widget.repository
                                      as AppointmentCareRepository,
                              clinic: widget.member.clinicId,
                              onSaved: model.load,
                              isCurrent: () =>
                                  mounted &&
                                  model.care[a['id']] != null &&
                                  model
                                      .rows('appointments')
                                      .any(
                                        (r) =>
                                            r['id'] == a['id'] &&
                                            r['version'] == a['version'],
                                      ),
                            ),
                          AppointmentLinksPanel(
                            data: model.links[a['id']],
                            patientName:
                                a['patient_name'] as String? ?? 'el paciente',
                          ),
                        ],
                      ),
                    ],
                  ),
                  trailing: PopupMenuButton<String>(
                    enabled:
                        !model.explicitPermissions ||
                        model.allowed('appointment.manage'),
                    onSelected: (state) => state == 'reprogramar'
                        ? form(
                            'Reprogramar cita',
                            'appointment_reschedule',
                            const [
                              RxField(
                                'starts_at',
                                'Nuevo inicio',
                                type: 'local_instant',
                                required: true,
                              ),
                              RxField(
                                'ends_at',
                                'Nuevo fin previsto (opcional)',
                                type: 'local_instant',
                              ),
                              RxField(
                                'reason',
                                'Motivo del cambio',
                                required: true,
                              ),
                            ],
                            initial: {
                              'id': a['id'],
                              'version': a['version'],
                              'starts_at': a['starts_at'],
                              'ends_at': a['end_is_estimate'] == true
                                  ? null
                                  : a['ends_at'],
                            },
                          )
                        : confirmAppointmentState(a, state),
                    itemBuilder: (_) => [
                      if (a['state'] == 'agendado')
                        const PopupMenuItem(
                          value: 'reprogramar',
                          child: Text('Reprogramar'),
                        ),
                      for (final s in switch (a['state']) {
                        'agendado' =>
                          careEnabled
                              ? ['cancelado']
                              : ['en_atencion', 'cancelado'],
                        'en_atencion' =>
                          careEnabled ? ['cancelado'] : ['listo', 'cancelado'],
                        'listo' => careEnabled ? <String>[] : ['entregado'],
                        _ => <String>[],
                      })
                        PopupMenuItem(
                          value: s,
                          child: Text(appointmentStateLabel(s)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
        if (activeSection == 'services' &&
            !model.busy &&
            model.data.isNotEmpty) ...[
          if (admin && canWrite('service.manage', legacy: admin))
            FilledButton(
              onPressed: () => service(),
              child: const Text('Nuevo servicio'),
            ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Organiza los servicios que ofrece tu clínica. Elige una categoría y agrega un servicio con su nombre y precio. Las cirugías pueden llevar el nombre del procedimiento.',
            ),
          ),
          for (final category in serviceCategories.entries)
            ExpansionTile(
              key: ValueKey('service-category-${category.key}'),
              title: Text(category.value),
              subtitle: Text(
                '${model.rows('services').where((s) => serviceCategory(s) == category.key).length} servicios registrados',
              ),
              children: [
                if (admin && canWrite('service.manage', legacy: admin))
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final example in serviceExamples[category.key]!)
                        ActionChip(
                          avatar: const Icon(VetIcons.add, size: 18),
                          label: Text(example),
                          onPressed: () => service(null, category.key, example),
                        ),
                    ],
                  ),
                if (admin && canWrite('service.manage', legacy: admin))
                  TextButton.icon(
                    icon: const Icon(VetIcons.add),
                    label: const Text(
                      'Otro servicio / subcategoría personalizada',
                    ),
                    onPressed: () => service(null, category.key),
                  ),
                for (final sub in <String>{
                  ...?serviceSubcategories[category.key],
                  for (final row
                      in model
                          .rows('services')
                          .where((s) => serviceCategory(s) == category.key))
                    serviceSubcategory(row),
                })
                  ExpansionTile(
                    title: Text(sub.isEmpty ? 'Sin subcategoría' : sub),
                    children: [
                      if (admin && canWrite('service.manage', legacy: admin))
                        TextButton.icon(
                          icon: const Icon(VetIcons.add),
                          label: const Text('Agregar servicio aquí'),
                          onPressed: () => service(null, category.key, '', sub),
                        ),
                      for (final row
                          in model
                              .rows('services')
                              .where(
                                (s) =>
                                    serviceCategory(s) == category.key &&
                                    serviceSubcategory(s) == sub,
                              ))
                        ListTile(
                          title: Text(
                            '${row['name']} · ${VetFormat.amount('${row['price']}')}',
                          ),
                          subtitle: Text(
                            'Comisión: ${row['commission_kind']} ${row['commission_value']}',
                          ),
                          trailing:
                              admin && canWrite('service.manage', legacy: admin)
                              ? IconButton(
                                  tooltip: 'Editar servicio',
                                  icon: const Icon(VetIcons.pencil),
                                  onPressed: () => service(row),
                                )
                              : null,
                        ),
                    ],
                  ),
              ],
            ),
        ],
        if (activeSection == 'services' &&
            !model.busy &&
            model.sectionAllowed('services'))
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Venta de productos y farmacia',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Text(
                    'Alimentos, accesorios, higiene y medicamentos. Gestiona existencias y precios en Inventario y registra las ventas en Caja.',
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed:
                            widget.canOpenInventory && widget.onNavigate != null
                            ? () => widget.onNavigate!('Inventario')
                            : null,
                        icon: const Icon(VetIcons.box),
                        label: const Text('Productos y farmacia'),
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            widget.canOpenSales && widget.onNavigate != null
                            ? () => widget.onNavigate!('Caja')
                            : null,
                        icon: const Icon(VetIcons.cashRegister),
                        label: const Text('Registrar venta'),
                      ),
                    ],
                  ),
                  if (!widget.canOpenInventory || !widget.canOpenSales)
                    const Text(
                      'Los accesos se habilitan según tus permisos de Inventario y Caja.',
                    ),
                ],
              ),
            ),
          ),
        if (activeSection == 'tasks') ...[
          if (widget.onNavigate != null)
            OutlinedButton.icon(
              onPressed: () => widget.onNavigate!('Productividad y semana'),
              icon: const Icon(VetIcons.calendar),
              label: const Text('Organizar tareas de la semana'),
            ),
          if (canWrite('team.manage', legacy: !widget.member.isPersonal))
            FilledButton(
              onPressed: () => form('Nuevo pendiente', 'task', [
                const RxField('title', 'Pendiente', required: true),
                RxField(
                  'assigned_to',
                  'Asignado a (vacío: todos)',
                  type: 'select',
                  options: people,
                ),
                RxField(
                  'mentioned_user_ids',
                  'Etiquetar integrantes',
                  type: 'multi_select',
                  options: people,
                ),
                const RxField(
                  'priority',
                  'Prioridad',
                  type: 'select',
                  options: {
                    'urgente': 'Urgente',
                    'media': 'Media',
                    'baja': 'Baja',
                  },
                  required: true,
                ),
              ]),
              child: const Text('Crear pendiente'),
            ),
          DropdownButton<String>(
            value: filter,
            items: [
              for (final f in ['pendientes', 'completadas', 'todas'])
                DropdownMenuItem(value: f, child: Text(f)),
            ],
            onChanged: (v) => setState(() => filter = v!),
          ),
          for (final t
              in model
                  .rows('tasks')
                  .where(
                    (t) =>
                        filter == 'todas' ||
                        (filter == 'pendientes') == (t['completed_at'] == null),
                  ))
            VetCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                title: Text('${t['title']} · ${t['priority']}'),
                subtitle: Text(
                  '${t['assigned_to'] == null ? 'Todos' : person(t['assigned_to'] as String)}${(t['mentioned_user_ids'] as List? ?? []).isEmpty ? '' : ' · Etiquetas: ${(t['mentioned_user_ids'] as List).map((id) => person('$id')).join(', ')}'}',
                ),
                trailing:
                    t['completed_at'] == null &&
                        canWrite(
                          'team.manage',
                          legacy: !widget.member.isPersonal,
                        )
                    ? IconButton(
                        tooltip: 'Completar pendiente',
                        icon: const Icon(VetIcons.check),
                        onPressed: () => form(
                          'Completar pendiente',
                          'task_complete',
                          const [],
                          initial: {'id': t['id']},
                        ),
                      )
                    : t['completed_at'] == null
                    ? const Icon(
                        Icons.schedule_rounded,
                        semanticLabel: 'Pendiente',
                      )
                    : const Icon(
                        VetIcons.checkDouble,
                        semanticLabel: 'Completada',
                      ),
              ),
            ),
        ],
        if (activeSection == 'messages' || activeSection == 'notices') ...[
          if (canWrite('team.manage', legacy: !widget.member.isPersonal))
            FilledButton(
              onPressed: () => form(
                activeSection == 'notices'
                    ? 'Publicar aviso'
                    : 'Mensaje al grupo',
                'message',
                [
                  RxField(
                    'category',
                    'Categoría',
                    type: 'select',
                    options: activeSection == 'notices'
                        ? const {'aviso': 'Aviso'}
                        : const {
                            'general': 'General',
                            'urgente': 'Urgente',
                            'turno': 'Turno',
                          },
                    required: true,
                  ),
                  const RxField(
                    'body',
                    'Mensaje (sin datos sensibles de pacientes o personal)',
                    required: true,
                  ),
                  RxField(
                    'mentioned_user_ids',
                    'Etiquetar integrantes',
                    type: 'multi_select',
                    options: people,
                  ),
                ],
              ),
              child: Text(
                activeSection == 'notices'
                    ? 'Publicar aviso'
                    : 'Escribir al grupo',
              ),
            ),
          for (final m
              in model
                  .rows('messages')
                  .where(
                    (m) =>
                        (m['category'] == 'aviso') ==
                        (activeSection == 'notices'),
                  ))
            VetCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: VetIconBox(
                  icon: Icons.campaign_outlined,
                  size: 36,
                  accent: Theme.of(context).colorScheme.primary,
                ),
                title: Text('${m['category']} · ${m['body']}'),
                subtitle: Text(
                  '${person(m['author_id'] as String)} · ${m['created_at']}${(m['mentioned_user_ids'] as List? ?? []).isEmpty ? '' : ' · Etiquetas: ${(m['mentioned_user_ids'] as List).map((id) => person('$id')).join(', ')}'}',
                ),
              ),
            ),
        ],
        if (activeSection == 'private_messages') ...[
          FilledButton(
            onPressed: () => form('Mensaje privado', 'private_message', [
              RxField(
                'recipient_id',
                'Buscar integrante del equipo',
                type: 'search_select',
                required: true,
                options: {
                  for (final e in people.entries)
                    if (e.key != widget.member.userId) e.key: e.value,
                },
              ),
              const RxField('body', 'Mensaje privado', required: true),
            ]),
            child: const Text('Escribir mensaje privado'),
          ),
          for (final m in model.rows('private_messages'))
            VetCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: VetIconBox(
                  icon: Icons.lock_outline,
                  size: 36,
                  accent: Theme.of(context).colorScheme.tertiary,
                ),
                title: Text('${m['body']}'),
                subtitle: Text(
                  m['author_id'] == widget.member.userId
                      ? 'Para ${person(m['recipient_id'] as String)} · ${m['created_at']}'
                      : 'De ${person(m['author_id'] as String)} · ${m['created_at']}',
                ),
              ),
            ),
        ],
        if (activeSection == 'suppliers') ...[
          OutlinedButton.icon(
            onPressed: () => widget.onNavigate?.call('Agenda telefónica'),
            icon: const Icon(VetIcons.phonebook),
            label: const Text('Agenda telefónica de personal y proveedores'),
          ),
          const Text(
            'Directorio y seguimiento de proveedores. Los adeudos se capturan manualmente y no modifican Caja.',
          ),
          if (model
              .rows('suppliers')
              .where(
                (s) =>
                    s['active'] != false &&
                    supplierVisitDays(s) != null &&
                    supplierVisitDays(s)! <= 3,
              )
              .isNotEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Visitas próximas o pendientes: ${model.rows('suppliers').where((s) => s['active'] != false && supplierVisitDays(s) != null && supplierVisitDays(s)! <= 3).length}. Revisa las fechas en la lista.',
                ),
              ),
            ),
          if (canWrite(
            'supplier.manage',
            legacy: admin || widget.member.role == ClinicRole.recepcion,
          ))
            FilledButton(
              onPressed: supplierForm,
              child: const Text('Agregar proveedor'),
            ),
          for (final s
              in model.rows('suppliers').where((s) => s['active'] != false))
            ListTile(
              title: Text('${s['name']} · ${s['kind'] ?? 'otro'}'),
              subtitle: Text(
                [
                  if ('${s['phone'] ?? ''}'.trim().isNotEmpty)
                    'Tel. ${s['phone']}'.trim(),
                  if ('${s['whatsapp'] ?? ''}'.trim().isNotEmpty)
                    'WhatsApp ${s['whatsapp']}',
                  if ('${s['email'] ?? ''}'.trim().isNotEmpty) '${s['email']}',
                  'Adeudo: ${displayMoney(s['balance'] ?? 0)}',
                  if (supplierVisitDays(s) != null)
                    supplierVisitDays(s)! < 0
                        ? 'Visita pendiente: ${s['visit_on']}'
                        : supplierVisitDays(s) == 0
                        ? 'Visita hoy'
                        : 'Próxima visita: ${s['visit_on']}',
                  if ('${s['notes'] ?? ''}'.trim().isNotEmpty)
                    '${s['notes']}'.trim(),
                ].join('\n'),
              ),
              isThreeLine: true,
              trailing: PopupMenuButton<String>(
                itemBuilder: (_) => [
                  for (final x in [
                    if ('${s['whatsapp'] ?? s['phone'] ?? ''}'
                        .trim()
                        .isNotEmpty)
                      'WhatsApp',
                    if ('${s['phone'] ?? ''}'.trim().isNotEmpty) 'Llamar',
                    if ('${s['email'] ?? ''}'.trim().isNotEmpty) 'Correo',
                    if (canWrite(
                      'supplier.manage',
                      legacy:
                          admin || widget.member.role == ClinicRole.recepcion,
                    ))
                      'Editar',
                    if (canWrite(
                      'supplier.manage',
                      legacy:
                          admin || widget.member.role == ClinicRole.recepcion,
                    ))
                      'Eliminar',
                  ])
                    PopupMenuItem(value: x, child: Text(x)),
                ],
                onSelected: (x) async {
                  if (x == 'Editar') return supplierForm(s);
                  if (x == 'Eliminar') return archiveSupplier(s);
                  if (x == 'Correo') {
                    await launchUrl(
                      Uri(scheme: 'mailto', path: '${s['email']}'),
                      mode: LaunchMode.externalApplication,
                    );
                    return;
                  }
                  final p =
                      '${x == 'WhatsApp' ? (s['whatsapp'] ?? s['phone']) : s['phone']}'
                          .replaceAll(RegExp(r'[^0-9+]'), '');
                  if (p.isEmpty) return;
                  final uri = x == 'WhatsApp'
                      ? Uri.https('wa.me', p.replaceAll('+', ''))
                      : Uri(scheme: 'tel', path: p);
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
              ),
            ),
        ],
        if (activeSection == 'acts') ...[
          if (widget.repository is CommissionRepository)
            CommissionPanel(
              repository: widget.repository as CommissionRepository,
              member: widget.member,
            ),
          Row(
            children: [
              IconButton(
                tooltip: 'Mes anterior',
                onPressed: () => setState(
                  () => commissionMonth = DateTime(
                    commissionMonth.year,
                    commissionMonth.month - 1,
                  ),
                ),
                icon: const Icon(VetIcons.chevronLeft),
              ),
              Expanded(
                child: Text(
                  'Comisiones de ${commissionMonth.month.toString().padLeft(2, '0')}/${commissionMonth.year}',
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                tooltip: 'Mes siguiente',
                onPressed: () => setState(
                  () => commissionMonth = DateTime(
                    commissionMonth.year,
                    commissionMonth.month + 1,
                  ),
                ),
                icon: const Icon(VetIcons.chevronRight),
              ),
            ],
          ),
          if (canWrite(
            'service.act.record',
            legacy: admin || widget.member.role == ClinicRole.recepcion,
          ))
            FilledButton(
              onPressed: () => form(
                'Registrar servicio realizado',
                'service_act',
                [
                  RxField(
                    'service_id',
                    'Servicio',
                    type: 'select',
                    options: {
                      for (final s in model.rows('services'))
                        s['id'] as String: s['name'] as String,
                    },
                    required: true,
                  ),
                  RxField(
                    'professional_id',
                    'Quién realizó el servicio',
                    type: 'select',
                    options: admin || widget.member.role == ClinicRole.recepcion
                        ? people
                        : {widget.member.userId: widget.member.role.label},
                    required: true,
                  ),
                  RxField(
                    'appointment_id',
                    'Cita opcional',
                    type: 'select',
                    options: {
                      for (final a in model.rows('appointments'))
                        a['id'] as String: a['patient_name'] as String,
                    },
                  ),
                ],
              ),
              child: const Text('Registrar servicio realizado'),
            ),
          if (model.allowed('service.act.read') || !model.explicitPermissions)
            TextButton(
              onPressed: exportPerformance,
              child: const Text('Exportar servicios y comisiones CSV'),
            ),
          for (final e in performance.entries)
            ListTile(
              title: Text(responsibleName(e.key.isEmpty ? null : e.key)),
              subtitle: Text(
                'Comisión registrada: ${e.value[0].display} · cobrada: ${e.value[1].display}',
              ),
            ),
          const Text(
            'Servicios realizados y comisión congelada. “Cobrado” exige venta vigente en caja; las devoluciones se muestran por separado en inventario.',
          ),
          for (final a in periodActs)
            ListTile(
              title: Text(
                '${a['name'] as String? ?? 'Sin nombre'} · ${a['price'] == null ? '—' : VetFormat.amount('${a['price']}')}',
              ),
              subtitle: Text(
                '${responsibleName(a['professional_id'] as String?)} · comisión ${a['commission'] == null ? '—' : VetFormat.amount('${a['commission']}')} · ${a['paid'] == true ? 'Cobrado' : 'Pendiente de cobro'}',
              ),
            ),
          if (!model.allowed('service.act.read') && model.explicitPermissions)
            const Text(
              'Solo se muestran los servicios realizados por tu cuenta.',
            ),
        ],
        if (!model.busy &&
            model.error == null &&
            activeSection != 'appointments' &&
            activeSection != 'blocked' &&
            (section == 'notices'
                ? model
                      .rows('messages')
                      .where((m) => m['category'] == 'aviso')
                      .isEmpty
                : section == 'messages'
                ? model
                      .rows('messages')
                      .where((m) => m['category'] != 'aviso')
                      .isEmpty
                : model.rows(section).isEmpty))
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('Sin registros visibles en esta sección.'),
          ),
        const SizedBox(height: 20),
      ],
    );
  }

  Map<String, List<Money>> get performance {
    final sums = <String, List<Money>>{};
    for (final a in periodActs) {
      final key = a['professional_id'] is String
          ? a['professional_id'] as String
          : '';
      final v = sums.putIfAbsent(
        key,
        () => [Money(BigInt.zero), Money(BigInt.zero)],
      );
      final commission = Money.parse(a['commission'] as String);
      v[0] = v[0] + commission;
      if (a['paid'] == true) v[1] = v[1] + commission;
    }
    return sums;
  }

  List<Map<String, dynamic>> get periodActs => model.rows('acts').where((a) {
    final date = DateTime.tryParse(a['created_at']?.toString() ?? '');
    return date != null &&
        date.toLocal().year == commissionMonth.year &&
        date.toLocal().month == commissionMonth.month;
  }).toList();

  Future<void> exportPerformance() async {
    try {
      final csv = BackupArchive.tableCsv([
        for (final act in model.rows('acts'))
          {
            ...act,
            'professional_name': responsibleName(
              act['professional_id'] as String?,
            ),
          },
      ]);
      await FilePicker.saveFile(
        fileName: 'servicios-comisiones.csv',
        bytes: Uint8List.fromList(utf8.encode('\uFEFF$csv')),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(operationError(e))));
      }
    }
  }

  Future<void> service([
    Map<String, dynamic>? s,
    String category = 'otro',
    String name = '',
    String subcategory = '',
  ]) => form(
    s == null ? 'Nuevo servicio' : 'Editar servicio',
    'service',
    const [
      RxField(
        'category',
        'Categoría del servicio',
        type: 'select',
        options: serviceCategories,
        required: true,
      ),
      RxField('name', 'Nombre del servicio / tipo de cirugía', required: true),
      RxField('subcategory', 'Subcategoría (puedes escribir una nueva)'),
      RxField('price', 'Precio MXN', required: true),
      RxField(
        'commission_kind',
        'Tipo de comisión',
        type: 'select',
        options: {'porcentaje': 'Porcentaje', 'bono': 'Bono fijo MXN'},
        required: true,
      ),
      RxField('commission_value', 'Valor de comisión', required: true),
    ],
    initial: s == null
        ? {
            'category': category,
            'subcategory': subcategory,
            'name': name,
            'commission_kind': 'bono',
            'commission_value': '0',
          }
        : {...s, 'category': serviceCategory(s)},
  );
}

String appointmentStateLabel(String state) => switch (state) {
  'agendado' => 'Agendada',
  'en_atencion' => 'En atención',
  'listo' => 'Lista para entrega',
  'entregado' => 'Entregada',
  'cancelado' => 'Cancelada',
  _ => state,
};
