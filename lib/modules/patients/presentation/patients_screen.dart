import '../../../core/widgets/neu_depth_action.dart';
import '../../../core/widgets/species_icons.dart';
import '../../../core/widgets/interface_motion.dart';
import '../../../core/widgets/brand_progress.dart';
import '../../../core/widgets/action_pastels.dart';
import '../../../core/widgets/neu_header_card.dart';
import '../../../vet_ui/vet_format.dart';
import '../../../core/widgets/app_heading_scope.dart';
import '../../../core/widgets/accent_glow.dart';
import '../domain/patient_contacts.dart';
import '../../ai/domain/ai_repository.dart';
import '../domain/patient_timeline.dart';
import 'patient_contact_panel.dart';
import 'contact_actions.dart';
import 'dart:async';
import '../domain/patient_activity.dart';
import '../application/patient_activity_model.dart';
import '../domain/clinical_record_fields.dart';
import 'preventive_booklet.dart';
import 'preventive_screen.dart';
import '../domain/preventive_repository.dart';
import '../../../core/widgets/workspace_panel.dart';
import 'patient_catalog.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../auth/domain/clinic_membership.dart';
import '../domain/patient_models.dart';
import '../domain/patient_repository.dart';
import '../domain/patient_identification.dart';
import 'patient_identification_screen.dart';
import 'patient_view_model.dart';
import 'patient_form.dart';
import 'event_form.dart';
import 'signature_pad.dart';
import 'weight_chart.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_theme.dart';

IconData _activityIcon(PatientActivityKind kind) => switch (kind) {
  PatientActivityKind.hospitalized => VetIcons.hospital,
  PatientActivityKind.consultation => VetIcons.stethoscope,
  PatientActivityKind.service => VetIcons.paw,
  PatientActivityKind.ready => VetIcons.checkCircle,
};

class PatientsScreen extends StatefulWidget {
  const PatientsScreen({
    super.key,
    required this.repository,
    required this.member,
    this.onOpenClinical,
    this.onOpenForms,
    this.onOpenDoseCalculations,
    this.onOpenMedicationRegister,
    this.onOpenLab,
    this.initialPatientId,
    this.focusPatientId,
    this.initialSearch = '',
    this.onOpenActivity,
    this.canOpenActivity,
    this.ai,
  });
  final String? initialPatientId;

  /// Select a patient after saving while keeping the catalog visible.
  final String? focusPatientId;
  final String initialSearch;
  final AiRepository? ai;
  final bool Function(String)? canOpenActivity;
  final Future<void> Function(String destination, String patientId)?
  onOpenActivity;
  final PatientRepository repository;
  final ClinicMembership member;
  final Future<void> Function(VetPatient)? onOpenClinical, onOpenForms;
  final Future<void> Function(VetPatient)? onOpenDoseCalculations;
  final Future<void> Function(VetPatient)? onOpenMedicationRegister;

  /// Abre las analiticas del paciente. Nulo cuando el modulo clinico no
  /// esta disponible para esta cuenta: entonces el boton no se pinta, en
  /// vez de pintarse y fallar al abrirse.
  final Future<void> Function(VetPatient)? onOpenLab;
  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

enum _RecordTab {
  overview('Resumen', Icons.badge_outlined),
  history('Historial', Icons.history_rounded),
  prevention('Preventiva', Icons.vaccines_outlined),
  lab('Laboratorio', Icons.science_outlined),
  treatment('Tratamientos', Icons.medication_outlined),
  documents('Documentos', Icons.folder_open_rounded);

  const _RecordTab(this.title, this.icon);
  final String title;
  final IconData icon;
}

class _PatientsScreenState extends State<PatientsScreen>
    with WidgetsBindingObserver {
  late final PatientViewModel model;
  final search = TextEditingController();
  final historySearch = TextEditingController();
  bool reading = false;
  bool showFocusedRecord = true;
  final recordStart = GlobalKey();
  final directory = GlobalKey();
  _RecordTab activeTab = _RecordTab.overview;

  void reveal(GlobalKey key) {
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = key.currentContext;
      if (!mounted || target == null) return;
      Scrollable.ensureVisible(
        target,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    });
  }

  String query = '';
  String? species;
  String historyQuery = '';
  EventKind? historyKind;
  bool historyOldestFirst = false, historyByReason = false;
  PatientActivityModel? activity;
  PatientActivityKind? activityFilter;
  Timer? activityTimer;
  bool foreground = true;

  @override
  void initState() {
    super.initState();
    search.text = widget.initialSearch;
    query = patientSearchText(search.text);
    model = PatientViewModel(widget.repository, widget.member);
    WidgetsBinding.instance.addObserver(this);
    if (widget.repository is PatientActivityRepository) {
      activity = PatientActivityModel(
        widget.repository as PatientActivityRepository,
        widget.member.clinicId,
      );
      activity!.load();
      activityTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        if (foreground) activity?.load();
      });
    }
    openInitialPatient();
  }

  Future<void> openInitialPatient() async {
    await model.load();
    final id = widget.initialPatientId ?? widget.focusPatientId;
    if (!mounted || id == null || model.error != null) {
      return;
    }
    final patient = model.patients.where((p) => p.id == id).firstOrNull;
    if (patient == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'El paciente no está disponible con tus permisos actuales.',
          ),
        ),
      );
      return;
    }
    await model.select(patient);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground) {
      activity?.load();
    } else {
      activity?.clear();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    activityTimer?.cancel();
    activity?.dispose();
    model.dispose();
    search.dispose();
    historySearch.dispose();
    super.dispose();
  }

  Future<void> create() async {
    // The route can outlive the list while permissions are refreshed. Capture
    // its repository/scope, not the list controller that may be disposed.
    final repository = widget.repository;
    final clinicId = widget.member.clinicId;
    final owners = List<VetOwner>.unmodifiable(model.owners);
    final saved = await openPatientForm(
      context,
      repository: repository,
      clinicId: clinicId,
      owners: owners,
    );
    if (mounted && saved != null) await model.load();
  }

  Future<void> add(EventKind kind, {bool history = false}) async {
    final patient = model.selected;
    if (patient == null) return;
    final theme = Theme.of(context);
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => Theme(
          data: theme,
          child: EventForm(
            ai: widget.ai,
            member: widget.member,
            kind: kind,
            history: history,
            patient: patient,
            save: (data, id) async => (await model.add(kind, data, id))
                ? null
                : model.error ?? 'No se pudo guardar.',
          ),
        ),
      ),
    );
  }

  Future<void> reminder(VetOwner owner, PatientEvent event) async {
    final phone = owner.phone.replaceAll(RegExp(r'[\s()+-]'), '');
    if (!RegExp(r'^\d{8,15}$').hasMatch(phone)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Registra un teléfono internacional válido del tutor para abrir WhatsApp.',
          ),
        ),
      );
      return;
    }
    final due = event.data['next_date'];
    final message =
        'Hola ${owner.name}. Recordatorio de ${model.member.clinicName}: ${model.selected!.name} tiene una fecha de ${event.data['type']} registrada para $due. Contáctanos para revisar la indicación y agendar, si corresponde.';
    final uri = Uri.https('wa.me', '/$phone', {'text': message});
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
          mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir WhatsApp.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir WhatsApp.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([model, ?activity]),
    builder: (context, _) {
      final patient = model.selected;
      final tabs = [
        _RecordTab.overview,
        _RecordTab.history,
        _RecordTab.prevention,
        if (widget.onOpenLab != null) _RecordTab.lab,
        if (widget.onOpenDoseCalculations != null ||
            widget.onOpenMedicationRegister != null)
          _RecordTab.treatment,
        if (model.access.medical || widget.onOpenClinical != null || widget.onOpenForms != null)
          _RecordTab.documents,
      ];
      final tab = tabs.contains(activeTab) ? activeTab : _RecordTab.overview;
      final documents = tab == _RecordTab.documents;
      final entries = documents
          ? model.events
                .where(
                  (e) =>
                      e.kind == EventKind.consent ||
                      e.formDocumentId != null ||
                      e.clinicalCaseId != null,
                )
                .toList()
          : model.events;
      final selectedWeight = lastRecordedWeight(model.events);
      final snapshot = activity?.snapshot;
      final colors = Theme.of(context).colorScheme;
      final neu = Theme.of(context).extension<WorkspaceStyle>()?.neumorphic == true &&
          !MediaQuery.highContrastOf(context);
      Color activityColor(PatientActivityKind kind) => switch (kind) {
        PatientActivityKind.hospitalized => colors.tertiary,
        PatientActivityKind.service when neu => colors.brightness == Brightness.dark
            ? VetColors.brandSky : const Color(0xff345e92),
        PatientActivityKind.ready when neu => VetColors.successOn(context),
        _ => colors.primary,
      };
      final softAlert = neu && colors.brightness == Brightness.dark;
      final alertInk = softAlert ? colors.error : colors.onErrorContainer;
      final historyOptions = [
        if (historyQuery.trim().isNotEmpty) 'Búsqueda activa',
        if (historyKind != null) historyKind!.label,
        if (historyOldestFirst) 'Más antiguas primero',
        if (historyByReason) 'Por motivo',
      ];
      final selectedActivity =
          snapshot != null &&
              activityFilter != null &&
              snapshot.allowed(activityFilter!)
          ? activityFilter
          : null;
      final speciesNames = <String, String>{
        for (final p in model.patients)
          if (p.species.trim().isNotEmpty)
            patientSearchText(p.species): p.species.trim(),
      };
      final selectedSpecies = speciesNames.containsKey(species)
          ? species
          : null;
      final speciesKeys = speciesNames.keys.toList()..sort();
      final matches = model.patients
          .where(
            (p) =>
                (selectedActivity == null ||
                    snapshot!
                        .forPatient(p.id)
                        .any((a) => a.kind == selectedActivity)) &&
                (selectedSpecies == null ||
                    patientSearchText(p.species) == selectedSpecies) &&
                patientSearchText('${p.name} ${p.species}').contains(query),
          )
          .toList();
      VetOwner? owner;
      if (patient != null && model.access.owners) {
        for (final o in model.owners) {
          if (o.id == patient.ownerId) {
            owner = o;
            break;
          }
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.initialPatientId == null &&
              (!reading || patient == null)) ...[
            SizedBox(key: directory),
            AppPageHeading(
              title: 'Pacientes y expedientes',
              screens: const {'Pacientes'},
            ),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                if (model.access.createPatient)
                  NeuDepthAction(
                    onPressed: model.busy ? null : create,
                    icon: const Icon(VetIcons.paw),
                    label: const Text('Nuevo paciente'),
                  ),
                NeuDepthAction(
                  secondary: true,
                  onPressed: model.busy
                      ? null
                      : () async {
                          await model.load();
                          await activity?.load();
                        },
                  icon: const Icon(VetIcons.refresh),
                  label: const Text('Actualizar'),
                ),
              ],
            ),
            if (model.busy) const BrandProgressBar(),
            if (model.error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  model.error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (activity != null) ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      snapshot == null
                          ? 'Actividad de pacientes'
                          : 'Actividad · ${VetFormat.dateFromIso(snapshot.day)} · ${VetFormat.timezone(snapshot.timezone)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (snapshot != null)
                    const Tooltip(
                      triggerMode: TooltipTriggerMode.tap,
                      message:
                          'Incluye hospitalizaciones y atenciones pendientes de días anteriores. Cada paciente se cuenta una vez.',
                      child: SizedBox.square(
                        dimension: 48,
                        child: Icon(Icons.info_outline_rounded, size: 19),
                      ),
                    ),
                ],
              ),
              if (activity!.busy) const BrandProgressBar(),
              if (activity!.error != null) Text(activity!.error!),
              if (snapshot != null) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    glowChip(
                      ChoiceChip(
                        label: Text('Todos (${model.patients.length})'),
                        selected: selectedActivity == null,
                        onSelected: (_) =>
                            setState(() => activityFilter = null),
                      ),
                    ),
                    for (final kind in PatientActivityKind.values)
                      if (snapshot.allowed(kind))
                        glowChip(
                          ChoiceChip(
                            avatar: selectedActivity == kind ? null : Icon(
                              _activityIcon(kind), size: 16,
                            ),
                            label: Text(
                              '${kind.label} (${snapshot.count(kind, model.patients.map((p) => p.id).toSet())})',
                            ),
                            selected: selectedActivity == kind,
                            onSelected: (_) =>
                                setState(() => activityFilter = kind),
                          ),
                        ),
                  ],
                ),
                if (!snapshot.hospitalAllowed || !snapshot.appointmentsAllowed)
                  const Text(
                    'Solo se muestra actividad de las áreas autorizadas.',
                  ),
              ],
            ],
            const SizedBox(height: 16),
            TextField(
              controller: search,
              decoration: const InputDecoration(
                labelText: 'Buscar paciente o especie',
                hintText: 'Ej. Luna o canino',
                prefixIcon: Icon(VetIcons.search),
              ),
              onChanged: (s) => setState(() => query = patientSearchText(s)),
            ),
            if (model.patients.isEmpty && !model.busy && model.error == null)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Text(
                  'Todavía no hay pacientes registrados en esta clínica.',
                ),
              ),
            if (!model.busy &&
                model.error == null &&
                model.patients.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  glowChip(
                    ChoiceChip(
                      labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                      label: const Text('Todas las especies'),
                      selected: selectedSpecies == null,
                      onSelected: (_) => setState(() => species = null),
                    ),
                  ),
                  for (final key in speciesKeys)
                    glowChip(
                      ChoiceChip(
                        labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                        avatar: selectedSpecies == key ? null : Icon(
                          indicatedSpeciesIcons([speciesNames[key]!]).firstOrNull?.$2 ?? VetIcons.paw,
                          size: 16,
                        ),
                        label: Text(speciesNames[key]!),
                        selected: selectedSpecies == key,
                        onSelected: (_) => setState(() => species = key),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '${matches.length} '
                '${matches.length == 1 ? 'coincidencia' : 'coincidencias'} de '
                '${model.patients.length} '
                '${model.patients.length == 1 ? 'paciente cargado' : 'pacientes cargados'}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (matches.isEmpty) ...[
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'No hay pacientes que coincidan con la búsqueda y la especie.',
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    search.clear();
                    query = '';
                    species = null;
                    activityFilter = null;
                  }),
                  child: const Text('Limpiar búsqueda y filtros'),
                ),
              ],
            ],
            for (final p in matches) ...[
              const SizedBox(height: 10),
              PatientCatalogTile(
                patient: p,
                selected: patient?.id == p.id,
                ownerName: model.owners
                    .where((o) => o.id == p.ownerId)
                    .firstOrNull
                    ?.name,
                lastWeightKg: patient?.id == p.id ? selectedWeight?.kg : null,
                lastWeightOn: patient?.id == p.id ? selectedWeight?.on : null,
                onTap: model.busy
                    ? null
                    : () {
                        setState(() {
                          historyQuery = '';
                          historySearch.clear();
                          historyKind = null;
                          activeTab = _RecordTab.overview;
                          reading = true;
                        });
                        model.select(p);
                        reveal(recordStart);
                      },
                activities: [
                  if (snapshot != null)
                    for (final item in snapshot.forPatient(p.id))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: BorderDirectional(
                              start: BorderSide(
                                width: 3,
                                color: activityColor(item.kind),
                              ),
                            ),
                            color: activityColor(item.kind).withValues(alpha: .09),
                          ),
                          child: ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                            ),
                            titleTextStyle: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(fontWeight: FontWeight.bold),
                            title: Row(
                              children: [
                                Icon(_activityIcon(item.kind), size: 18,
                                  color: activityColor(item.kind)),
                                const SizedBox(width: 6),
                                Expanded(child: Text('${item.kind.label} · ${item.detail}')),
                              ],
                            ),
                            subtitle: Text(
                              '${item.kind == PatientActivityKind.hospitalized ? 'Ingreso' : 'Cita'}: ${item.localTime} · ${VetFormat.timezone(snapshot.timezone)}${item.responsible.isEmpty ? '' : ' · Responsable: ${item.responsible}'}',
                            ),
                            trailing:
                                (widget.onOpenActivity == null ||
                                    widget.canOpenActivity?.call(
                                          item.destination,
                                        ) ==
                                        false)
                                ? null
                                : const Icon(VetIcons.externalLink),
                            onTap:
                                (widget.onOpenActivity == null ||
                                    widget.canOpenActivity?.call(
                                          item.destination,
                                        ) ==
                                        false)
                                ? null
                                : () async {
                                    await widget.onOpenActivity!(
                                      item.destination,
                                      p.id,
                                    );
                                    if (mounted) await activity?.load();
                                  },
                          ),
                        ),
                      ),
                ],
              ),
            ],
          ],
          if (widget.initialPatientId != null) ...[
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: model.busy ? null : openInitialPatient,
                icon: const Icon(VetIcons.refresh),
                label: const Text('Actualizar expediente'),
              ),
            ),
            if (!model.busy && model.error == null && patient == null)
              const Text(
                'El paciente no está disponible con tus permisos actuales.',
              ),
          ],
          if (widget.initialPatientId != null && model.busy)
            const BrandProgressBar(),
          if (widget.initialPatientId != null && model.error != null)
            Text(model.error!),
          if (patient != null &&
              (reading ||
                  widget.initialPatientId != null ||
                  (showFocusedRecord && widget.focusPatientId != null))) ...[
            SizedBox(key: recordStart),
            if (widget.initialPatientId == null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.arrow_back_rounded),
                  label: const Text('Volver a pacientes'),
                  onPressed: () {
                    setState(() {
                      reading = false;
                      showFocusedRecord = false;
                    });
                    reveal(directory);
                  },
                ),
              ),
            if (reading && model.busy) const BrandProgressBar(),
            if (reading && model.error != null) Text(model.error!),
            PatientIdentity(
              patient: patient,
              lastWeightKg: selectedWeight?.kg,
              lastWeightOn: selectedWeight?.on,
              ownerName: model.access.owners ? owner?.name : null,
            ),
            if (model.access.clinical && !model.busy && model.error == null)
              for (final allergy in model.events.where(
                (e) => e.kind == EventKind.allergy,
              ))
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: softAlert
                          ? Color.alphaBlend(colors.error.withValues(alpha: .12), colors.surface)
                          : colors.errorContainer,
                      border: softAlert
                          ? Border.all(color: colors.error.withValues(alpha: .55))
                          : null,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          color: alertInk,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Alergia registrada: ${allergy.data['substance']} · ${allergy.data['reaction']}',
                            style: TextStyle(
                              color: alertInk,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            if (model.access.clinical) ...[
              const SizedBox(height: 12),
              DefaultTabController(
                key: ValueKey((patient.id, tabs.map((t) => t.name).join(','))),
                length: tabs.length,
                animationDuration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 190),
                initialIndex: tabs.indexOf(tab),
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  dividerColor: neu ? Colors.transparent : null,
                  indicatorSize: neu ? TabBarIndicatorSize.tab : null,
                  indicator: neu
                      ? BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: colors.primary.withValues(alpha: .55)),
                          gradient: LinearGradient(colors: [
                            colors.primary.withValues(alpha: .17),
                            VetColors.lilac.withValues(alpha: .13),
                          ]),
                          boxShadow: [
                            BoxShadow(
                              color: colors.primary.withValues(alpha: .10),
                              blurRadius: 8,
                              spreadRadius: -2,
                            ),
                          ],
                        )
                      : null,
                  labelColor: neu ? colors.onSurface : null,
                  unselectedLabelColor: neu ? colors.onSurfaceVariant : null,
                  labelPadding: const EdgeInsets.symmetric(horizontal: 14),
                  onTap: (index) {
                    FocusManager.instance.primaryFocus?.unfocus();
                    setState(() => activeTab = tabs[index]);
                  },
                  tabs: [
                    for (final item in tabs)
                      Tab(
                        text: item.title,
                        icon: !neu
                            ? Icon(item.icon, size: 20)
                            : item == tab
                            ? VetIconBox(
                                icon: item.icon,
                                size: 28,
                                accent: colors.primary,
                                softGlyphGlow: true,
                              )
                            : Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: colors.onSurface.withValues(alpha: .06),
                                  borderRadius: BorderRadius.circular(9),
                                ),
                                child: Icon(item.icon, size: 18),
                              ),
                        iconMargin: const EdgeInsets.only(bottom: 4),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],
            RecordTabReveal(
              key: ValueKey((patient.id, tab, model.access.clinical)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!model.access.clinical || tab == _RecordTab.overview) ...[
                    if (const bool.fromEnvironment(
                          'VETDOSIS_PATIENT_IDENTIFICATION',
                        ) &&
                        model.access.createPatient &&
                        widget.repository is PatientIdentificationRepository)
                      OutlinedButton(
                        onPressed: () => Navigator.push<bool>(
                          context,
                          MaterialPageRoute<bool>(
                            builder: (_) => PatientIdentificationScreen(
                              repository:
                                  widget.repository
                                      as PatientIdentificationRepository,
                              clinic: widget.member.clinicId,
                              patient: patient.id,
                            ),
                          ),
                        ),
                        child: const Text('Identificación opcional'),
                      ),
                    if (model.access.owners)
                      WorkspacePanel(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: owner == null
                              ? const Text('Tutor pendiente de capturar.')
                              : widget.repository is PatientContactRepository
                              ? PatientContactPanel(
                                  key: ValueKey(
                                    'contact:${widget.member.userId}:${widget.member.clinicId}:${patient.id}:${owner.id}',
                                  ),
                                  repository:
                                      widget.repository as PatientContactRepository,
                                  clinic: widget.member.clinicId,
                                  patient: patient.id,
                                  patientName: patient.name,
                                  onSaved: () async {
                                    await model.load();
                                    if (mounted) await model.select(patient);
                                  },
                                )
                              : ContactActions(
                                  owner: {
                                    'id': owner.id,
                                    'name': owner.name,
                                    'phone': owner.phone,
                                    'email': owner.email,
                                    'address': owner.address,
                                  },
                                  patientName: patient.name,
                                ),
                        ),
                      ),
                  ],
                  if (model.access.clinical) ...[
                    if (tab == _RecordTab.overview) ...[
                      WeightChart(events: model.events),
                      if (model.access.canAdd(EventKind.soap))
                        OutlinedButton.icon(
                          style: ActionPastel.lilac.inTheme(context),
                          onPressed: model.busy
                              ? null
                              : () => add(EventKind.soap, history: true),
                          icon: const Icon(VetIcons.clipboardList),
                          label: const Text('Registrar historia clínica'),
                        ),
                      for (final e in patientTimeline(model.events).where(
                        (e) =>
                            e.kind == EventKind.soap &&
                            e.data['record_type'] == 'clinical_history',
                      ))
                        ExpansionTile(
                          leading: const VetIconBox(
                            icon: VetIcons.clipboardPaw,
                            accent: VetColors.lilac,
                            size: 34,
                            softGlyphGlow: true,
                          ),
                          title: Text('Historia clínica · ${VetFormat.dateFromIso(e.data['date'])}'),
                          subtitle: Text(
                            'Registro: ${patientEventTimestamp(context, e.createdAt)} · ${e.createdBy}',
                          ),
                          children: [
                            for (final field in historyFields.entries)
                              if ('${e.data[field.key] ?? ''}'.isNotEmpty)
                                ListTile(
                                  title: Text(field.value),
                                  subtitle: Text('${e.data[field.key]}'),
                                ),
                          ],
                        ),
                    ],
                    if (tab == _RecordTab.prevention) ...[
                      PreventiveBooklet(events: model.events),
                      if (widget.repository is PreventiveRepository)
                        OutlinedButton.icon(
                          style: ActionPastel.mint.inTheme(context),
                          icon: const Icon(VetIcons.book),
                          label: const Text(
                            'Abrir carnet · comprobantes y próximas citas',
                          ),
                          onPressed: model.busy
                              ? null
                              : () async {
                                  await Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => PreventiveScreen(
                                        key: ValueKey(
                                          'booklet-${widget.member.userId}-${widget.member.clinicId}-${patient.id}',
                                        ),
                                        repository:
                                            widget.repository as PreventiveRepository,
                                        clinic: widget.member.clinicId,
                                        patient: patient.id,
                                        clinicName: widget.member.clinicName,
                                      ),
                                    ),
                                  );
                                  if (mounted) await model.select(patient);
                                },
                        ),
                    ],
                    if (tab == _RecordTab.lab) ...[
                      if (widget.onOpenLab != null)
                        OutlinedButton.icon(
                          style: ActionPastel.lilac.inTheme(context),
                          icon: const Icon(Icons.science_outlined),
                          label: const Text('Analíticas de laboratorio'),
                          onPressed: model.busy
                              ? null
                              : () async {
                                  await widget.onOpenLab!(patient);
                                  if (mounted) await model.select(patient);
                                },
                        ),
                    ],
                    if (tab == _RecordTab.treatment) ...[
                      if (widget.onOpenMedicationRegister != null)
                        OutlinedButton.icon(
                          style: ActionPastel.mint.inTheme(context),
                          icon: const Icon(VetIcons.medicineBottle),
                          label: const Text('Registro de medicación / Grupo I'),
                          onPressed: model.busy
                              ? null
                              : () => widget.onOpenMedicationRegister!(patient),
                        ),
                      if (widget.onOpenDoseCalculations != null)
                        OutlinedButton.icon(
                          style: ActionPastel.sky.inTheme(context),
                          icon: const Icon(VetIcons.calculator),
                          label: const Text('Dosis e historial de cálculos'),
                          onPressed: model.busy
                              ? null
                              : () => widget.onOpenDoseCalculations!(patient),
                        ),
                    ],
                    if (documents) ...[
                      if (widget.onOpenForms != null)
                        FilledButton.icon(
                          icon: const Icon(VetIcons.documentCheck),
                          label: const Text('Llenar o consultar formatos'),
                          onPressed: model.busy ? null : () async {
                            await widget.onOpenForms!(patient);
                            if (mounted) await model.select(patient);
                          },
                        ),
                      if (widget.onOpenClinical != null)
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            tapTargetSize: MaterialTapTargetSize.padded,
                          ),
                          onPressed: model.busy
                              ? null
                              : () async {
                                  await widget.onOpenClinical!(patient);
                                  if (mounted) await model.select(patient);
                                },
                          child: const Text('Casos clínicos / hoja quirúrgica'),
                        ),
                    ],
                    if (tab == _RecordTab.overview ||
                        tab == _RecordTab.prevention ||
                        documents) ...[
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final kind in switch (tab) {
                            _RecordTab.overview => [
                              EventKind.soap,
                              EventKind.weight,
                              EventKind.allergy,
                            ],
                            _RecordTab.prevention => [EventKind.preventive],
                            _RecordTab.documents => [EventKind.consent],
                            _ => <EventKind>[],
                          })
                            if (model.access.canAdd(kind))
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 8,
                                  ),
                                  tapTargetSize: MaterialTapTargetSize.padded,
                                ).merge(
                                  switch (kind) {
                                    EventKind.weight => ActionPastel.mint,
                                    EventKind.allergy => ActionPastel.peach,
                                    EventKind.preventive => ActionPastel.lilac,
                                    _ => ActionPastel.sky,
                                  }.inTheme(context),
                                ),
                                onPressed: model.busy ? null : () => add(kind),
                                child: Text('Agregar ${kind.label.toLowerCase()}'),
                              ),
                        ],
                      ),
                    ],
                    if (tab == _RecordTab.history) ...[
                      Text(
                        'Historial clínico',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      VetCard(
                        padding: EdgeInsets.zero,
                        child: ExpansionTile(
                          key: ValueKey('history-filters:${patient.id}'),
                          maintainState: true,
                          shape: const Border(),
                          collapsedShape: const Border(),
                          leading: Icon(Icons.tune_rounded, color: colors.primary),
                          title: const Text('Filtros y orden'),
                          subtitle: historyOptions.isEmpty
                              ? null
                              : Text(historyOptions.join(' · ')),
                          childrenPadding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
                          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextField(
                              key: ValueKey('history-search:${patient.id}'),
                              controller: historySearch,
                              decoration: const InputDecoration(
                                labelText: 'Buscar por motivo de consulta',
                                hintText: 'Ej. Vacunación',
                                prefixIcon: Icon(VetIcons.search),
                              ),
                              onChanged: (value) => setState(() => historyQuery = value),
                            ),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<EventKind?>(
                              key: ValueKey(
                                'history-kind:${patient.id}:${historyKind?.name}',
                              ),
                              initialValue: historyKind,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Tipo de entrada',
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: null,
                                  child: Text('Todas las entradas'),
                                ),
                                for (final kind in EventKind.values)
                                  DropdownMenuItem(value: kind, child: Text(kind.label)),
                              ],
                              onChanged: (value) => setState(() => historyKind = value),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                glowChip(
                                  FilterChip(
                                    label: const Text('Más antiguas primero'),
                                    selected: historyOldestFirst,
                                    onSelected: (value) =>
                                        setState(() => historyOldestFirst = value),
                                  ),
                                ),
                                glowChip(
                                  FilterChip(
                                    label: const Text('Agrupar por motivo'),
                                    selected: historyByReason,
                                    onSelected: (value) =>
                                        setState(() => historyByReason = value),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Orden por fecha clínica. Fechas preventivas desconocidas: se usa la fecha de registro. El motivo agrupa consultas, sin unir ni modificar documentos.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (model.events.isEmpty && !model.busy)
                        const Text('Sin entradas clínicas registradas.'),
                      if (model.events.isNotEmpty &&
                          patientTimeline(
                            model.events,
                            query: historyQuery,
                            kind: historyKind,
                          ).isEmpty)
                        const Text(
                          'Sin coincidencias para estos filtros; el expediente original se conserva.',
                        ),
                    ],
                    if (documents &&
                        entries.isEmpty &&
                        !model.busy &&
                        model.error == null)
                      const Text('Sin documentos vinculados en este expediente.'),
                    if (documents || tab == _RecordTab.history)
                      for (final event in patientTimeline(
                        entries,
                        query: documents ? '' : historyQuery,
                        kind: documents ? null : historyKind,
                        oldestFirst: historyOldestFirst,
                        byReason: !documents && historyByReason,
                      ))
                        _RecordEntry(
                          timeline: neu && !documents,
                          title: event.data['record_type'] == 'clinical_history'
                              ? 'Historia clínica'
                              : event.data['record_type'] == 'care_discharge'
                              ? 'Cierre de consulta e indicaciones'
                              : event.kind.label,
                          icon: switch (event.kind) {
                            EventKind.soap => VetIcons.stethoscope,
                            EventKind.weight => VetIcons.scale,
                            EventKind.allergy => VetIcons.alertTriangle,
                            EventKind.preventive => VetIcons.syringe,
                            EventKind.consent => VetIcons.documentCheck,
                          },
                          color: switch (event.kind) {
                            EventKind.soap => VetColors.brandSky,
                            EventKind.weight => VetColors.mint,
                            EventKind.allergy => Theme.of(context).colorScheme.error,
                            EventKind.preventive => VetColors.lavender,
                            EventKind.consent => VetColors.violet,
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const VetIconBox(icon: VetIcons.calendar, accent: VetColors.violet, size: 28),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        event.kind == EventKind.preventive
                                            ? preventiveDateLabel(event.data)
                                            : VetFormat.dateFromIso(event.data['date'] ?? 'Fecha no registrada'),
                                        style: Theme.of(context).textTheme.bodySmall,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                if (event.formDocumentId != null ||
                                    event.clinicalCaseId != null)
                                  Text(
                                    event.clinicalCaseId != null
                                        ? 'Consulta el caso y sus anexos en Casos clínicos.'
                                        : 'Documento vinculado al expediente. Consulta el PDF firmado en Formatos.',
                                  ),
                                ...switch (event.kind) {
                                  EventKind.soap => [
                                    Text(
                                      'Motivo: ${event.data['reason']}',
                                      style: Theme.of(context).textTheme.titleSmall,
                                    ),
                                    for (final pair in <(String, String)>[
                                      ('subjective', 'Subjetivo'),
                                      ('objective', 'Objetivo'),
                                      ('assessment', 'Valoración'),
                                      ('plan', 'Plan'),
                                    ])
                                      if ((event.data[pair.$1]?.toString() ?? '').isNotEmpty)
                                        _soapDetail(pair.$2, '${event.data[pair.$1]}'),
                                  ],
                                  EventKind.weight => [
                                    Text(
                                      'Peso registrado: ${event.data['kg']} kg',
                                      style: Theme.of(context).textTheme.titleSmall,
                                    ),
                                  ],
                                  EventKind.allergy => [
                                    Text(
                                      '${event.data['substance']} · ${event.data['reaction']}',
                                      style: TextStyle(
                                        color: Theme.of(context).colorScheme.error,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    Text(event.data['notes'] as String? ?? ''),
                                  ],
                                  EventKind.preventive => [
                                    Text(preventiveOriginLabel(event.data)),
                                    if ('${event.data['coverage'] ?? ''}'.isNotEmpty)
                                      Text(
                                        'Coberturas / tipo: ${event.data['coverage']}',
                                      ),
                                    Text(
                                      '${event.data['type']} · ${event.data['product']}',
                                    ),
                                    Text(
                                      'Lote: ${event.data['batch'] ?? 'Pendiente'}',
                                    ),
                                    if (event.data['next_date'] != null) ...[
                                      Text(
                                        'Próxima fecha: ${event.data['next_date']}',
                                      ),
                                      if (owner != null)
                                        TextButton.icon(
                                          onPressed: () => reminder(owner!, event),
                                          icon: const Icon(VetIcons.chat),
                                          label: const Text(
                                            'Preparar recordatorio por WhatsApp',
                                          ),
                                        ),
                                    ],
                                    Text(event.data['notes'] as String? ?? ''),
                                  ],
                                  EventKind.consent => [
                                    Text(event.data['procedure'] as String),
                                    Text('Tutor firmante: ${event.data['signer']}'),
                                    Text(event.data['text'] as String),
                                    SizedBox(
                                      height: 120,
                                      child: CustomPaint(
                                        painter: SignaturePainter(
                                          (event.data['signature'] as List)
                                              .map(
                                                (p) => p == null
                                                    ? null
                                                    : Offset(
                                                        (p[0] as num).toDouble(),
                                                        (p[1] as num).toDouble(),
                                                      ),
                                              )
                                              .toList(),
                                          Theme.of(context).colorScheme.onSurface,
                                        ),
                                      ),
                                    ),
                                  ],
                                },
                                const SizedBox(height: 8),
                                Text(
                                  'Registrado: ${patientEventTimestamp(context, event.createdAt)} · Usuario: ${event.createdBy}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                  ] else
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        'Tu rol permite consultar datos generales del paciente. El expediente clínico requiere acceso de MVZ, admin o auxiliar.',
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ],
      );
    },
  );
}

class _RecordEntry extends StatelessWidget {
  const _RecordEntry({
    required this.timeline,
    required this.title,
    required this.icon,
    required this.color,
    required this.child,
  });

  final bool timeline;
  final String title;
  final IconData icon;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final card = NeuHeaderCard(title: title, icon: icon, color: color, child: child);
    if (!timeline || MediaQuery.textScalerOf(context).scale(14) > 20) return card;
    return Stack(
      children: [
        PositionedDirectional(
          top: 0, bottom: 0, start: 5, width: 2,
          child: ColoredBox(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        PositionedDirectional(
          start: 0, top: 29,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2),
              boxShadow: [BoxShadow(color: color.withValues(alpha: .35), blurRadius: 6)],
            ),
            child: const SizedBox.square(dimension: 12),
          ),
        ),
        Padding(padding: const EdgeInsetsDirectional.only(start: 18), child: card),
      ],
    );
  }
}

Widget _soapDetail(String label, String value) {
  final (icon, accent) = switch (label) {
    'Subjetivo' => (VetIcons.clipboardList, VetColors.brandSky),
    'Objetivo' => (VetIcons.stethoscope, VetColors.mint),
    'Valoración' => (VetIcons.heartPulse, VetColors.lavender),
    _ => (VetIcons.clipboardChecks, VetColors.violet),
  };
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: VetCard(
      accent: accent,
      padding: const EdgeInsets.all(10),
      radius: 14,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VetIconBox(icon: icon, accent: accent, size: 30),
          const SizedBox(width: 8),
          Expanded(child: Text('$label: $value')),
        ],
      ),
    ),
  );
}
