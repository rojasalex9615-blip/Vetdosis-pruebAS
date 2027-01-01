import '../../../vet_ui/record_typography.dart';
import '../../patients/domain/patient_models.dart';
import '../../../core/widgets/brand_progress.dart';
import '../../../core/widgets/action_pastels.dart';
import '../../doses/data/personal_dose_repository.dart';
import '../../calculations/data/reference_library_repository.dart';
import '../../../core/widgets/app_heading_scope.dart';
import '../../../core/widgets/neu_header_card.dart';
import '../../prescribing/domain/prescribing_repository.dart';
import '../../ai/domain/ai_repository.dart';
import '../clinical/clinical_repository.dart';
import '../clinical/clinical_screen.dart';
import '../clinical/death_screen.dart';
import 'package:flutter/material.dart';
import '../../auth/domain/clinic_membership.dart';
import '../../patients/domain/patient_repository.dart';
import '../domain/form_models.dart';
import '../domain/form_repository.dart';
import 'form_view_model.dart';
import 'template_editor.dart';
import 'document_editor.dart';
import 'document_flow_screen.dart';
import 'form_pdf_screen.dart';
import 'branding_editor.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';

class FormsScreen extends StatefulWidget {
  const FormsScreen({
    super.key,
    required this.repository,
    required this.patients,
    this.patient,
    required this.member,
    this.clinical,
    this.prescribing,
    this.ai,
    this.personalDoses,
    this.referenceLibrary,
  });
  final FormRepository repository;
  final PersonalDoseRepository? personalDoses;
  final ReferenceLibraryRepository? referenceLibrary;
  final ClinicalRepository? clinical;
  final PrescribingRepository? prescribing;
  final AiRepository? ai;
  final PatientRepository patients;
  final VetPatient? patient;
  final ClinicMembership member;
  @override
  State<FormsScreen> createState() => _FormsScreenState();
}

class _FormsScreenState extends State<FormsScreen> {
  late final FormViewModel model;
  bool professionalAdmin = false;
  @override
  void initState() {
    super.initState();
    model = FormViewModel(widget.repository, widget.member);
    model.load();
    if (widget.member.role == ClinicRole.admin && widget.prescribing != null) {
      loadProfessional();
    }
  }

  Future<void> loadProfessional() async {
    try {
      final rows = await widget.prescribing!.read('rx_profiles', {
        'p_clinic': widget.member.clinicId,
      });
      if (mounted) {
        setState(
          () => professionalAdmin = (rows as List).any(
            (p) =>
                p['user_id'] == widget.member.userId && p['authorized'] == true,
          ),
        );
      }
    } catch (_) {
      if (mounted) setState(() => professionalAdmin = false);
    }
  }

  @override
  void dispose() {
    model.dispose();
    super.dispose();
  }

  Future<void> editor(
    FormTemplateVersion version, {
    bool restore = false,
  }) async {
    Map<String, dynamic>? base;
    if (restore) {
      try {
        base = (await widget.repository.version(version.baseVersionId!)).schema;
      } catch (_) {
        message('No se pudo obtener la versión base exacta.');
        return;
      }
      if (!mounted) return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => TemplateEditor(
          repository: widget.repository,
          clinicId: widget.member.clinicId,
          original: version,
          restore: base,
          canApprove: model.canApproveTemplates,
        ),
      ),
    );
    if (mounted) await model.load();
  }

  void message(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  bool previewing = false;
  Future<void> preview(FormTemplateVersion version) async {
    if (previewing || model.busy) return;
    setState(() => previewing = true);
    try {
      final clinic = widget.member.clinicId;
      final branding = await widget.repository.branding(clinic);
      if (!mounted) return;
      final pdf = await widget.repository.templatePreview(
        clinic,
        version.schema,
        branding,
      );
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => FormPdfScreen(
            pdf: pdf,
            title: 'Guía de llenado',
            templatePreview: true,
          ),
        ),
      );
    } catch (_) {
      message('No se pudo cargar la guía. Revisa conexión y permisos.');
    } finally {
      if (mounted) setState(() => previewing = false);
    }
  }

  Future<void> create(FormTemplateVersion version) async {
    try {
      final patient = widget.patient;
      if (patient != null && patient.clinicId != widget.member.clinicId) return;
      final patients = patient == null
          ? await widget.patients.patients(widget.member.clinicId)
          : <VetPatient>[];
      final branding = await widget.repository.branding(widget.member.clinicId);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => DocumentEditor(
            ai: widget.ai,
            repository: widget.repository,
            member: widget.member,
            professionalAdmin: professionalAdmin,
            prescribing: widget.prescribing,
            template: version,
            patients: patients,
            linkedPatient: patient,
            initialBranding: branding,
            draftOnly: model.documentsKnown,
            deferAuthorship: model.individualFlow,
            draftResponsibles: model.documentResponsibles,
          ),
        ),
      );
      if (mounted) await model.load();
    } catch (_) {
      message('No se pudieron consultar los pacientes.');
    }
  }

  bool canCreate(FormTemplateVersion version) => model.documentsKnown
      ? model.canCreateDraft(version)
      : (model.documentsAvailable &&
            (model.access.finalize || professionalAdmin) &&
            version.clinicId != null &&
            version.approved);

  Future<void> open(FormDocument doc) async {
    try {
      if (doc.signed) {
        final pdf = await widget.repository.pdf(doc.id);
        if (!mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => FormPdfScreen(
              pdf: pdf,
              title: 'PDF firmado',
              signed: true,
              receipt:
                  model.individualFlow &&
                      widget.repository is FormIssuanceRepository
                  ? () => (widget.repository as FormIssuanceRepository).receipt(
                      doc.id,
                      pdf.hash,
                    )
                  : null,
            ),
          ),
        );
      } else if (model.individualFlow) {
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => DocumentFlowScreen(
              repository: widget.repository,
              id: doc.id,
              edit: (current, choices) async {
                await Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => DocumentEditor(
                      ai: widget.ai,
                      repository: widget.repository,
                      member: widget.member,
                      document: current,
                      fieldChoices: choices,
                      draftOnly: true,
                      draftResponsibles: model.documentResponsibles,
                    ),
                  ),
                );
              },
            ),
          ),
        );
      } else {
        if (model.documentsKnown && doc.snapshot['can_edit'] != true) {
          message(
            'Este borrador requiere revisión de su responsable antes de continuar.',
          );
          return;
        }
        if (!mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => DocumentEditor(
              ai: widget.ai,
              repository: widget.repository,
              member: widget.member,
              professionalAdmin: professionalAdmin,
              prescribing: widget.prescribing,
              document: doc,
              draftOnly: model.documentsKnown,
              draftResponsibles: model.documentResponsibles,
            ),
          ),
        );
      }
      if (mounted) await model.load();
    } catch (_) {
      message('No se pudo abrir el documento. Revisa acceso y conexión.');
    }
  }

  Future<void> branding() async {
    if (model.templates.isEmpty) return;
    try {
      final data = await widget.repository.branding(widget.member.clinicId);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => BrandingEditor(
            clinicName: widget.member.displayName,
            repository: widget.repository,
            clinicId: widget.member.clinicId,
            schema: model.templates.first.schema,
            initial: data,
          ),
        ),
      );
    } catch (_) {
      message('No se pudo abrir la configuración.');
    }
  }

  Future<void> history(FormTemplateVersion version) async {
    try {
      final items = await widget.repository.history(version.templateId);
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => SafeArea(
          child: ListView(
            children: [
              const ListTile(
                leading: Icon(VetIcons.history),
                title: Text('Historial de versiones (solo lectura)'),
              ),
              if (items.isEmpty)
                const VetNotice(text: 'Aún no hay versiones para mostrar.'),
              for (final v in items)
                ListTile(
                  leading: Icon(
                    v.approved ? VetIcons.checkCircle : VetIcons.clock,
                    color: v.approved
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.tertiary,
                  ),
                  title: Text(
                    'Versión ${v.version} · ${v.approved ? 'aprobada por clínica' : 'pendiente de revisión'}',
                  ),
                  subtitle: Text(
                    '${v.reason}\n${v.createdAt ?? ''} · Autor: ${v.createdBy ?? 'catálogo base'}',
                  ),
                ),
            ],
          ),
        ),
      );
    } catch (_) {
      message('No se pudo consultar el historial.');
    }
  }

  Iterable<FormDocument> get records {
    final patient = widget.patient;
    if (patient == null) return model.documents;
    return model.documents.where(
      (doc) =>
          patient.clinicId == widget.member.clinicId &&
          doc.snapshot['patient']?['id'] == patient.id,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.patient case final patient?)
          NeuHeaderCard(
            icon: VetIcons.paw,
            title: patient.name,
            color: const Color(0xFF65CDE2),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                '${patient.species} · Los formatos nuevos se vincularán a este expediente.',
                style: context.recordDetail,
              ),
            ),
          )
        else ...[
          const AppPageHeading(
            title: 'Formatos y consentimientos',
            screens: {'Formatos'},
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Plantillas de referencia. El contenido final es responsabilidad de la clínica. La aprobación de una plantilla no significa que un tutor haya firmado un documento.',
            ),
          ),
          if (!model.templateKnown && widget.member.role == ClinicRole.admin)
            const Text(
              'El administrador edita plantillas y consulta documentos. Para emitir clínicamente como administrador también necesita habilitación profesional vigente del servidor.',
            ),
        ],
        OutlinedButton.icon(
          style: ActionPastel.sky.inTheme(context),
          onPressed: model.busy ? null : model.load,
          icon: const Icon(VetIcons.refresh),
          label: const Text('Actualizar'),
        ),
        if (widget.patient == null && model.canBrand)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: OutlinedButton(
              style: ActionPastel.lilac.inTheme(context),
              onPressed: model.busy ? null : branding,
              child: const Text('Membrete y logo de la clínica'),
            ),
          ),
        if (model.busy) const BrandProgressBar(),
        if (model.error != null) Text(model.error!),
        if (widget.patient == null) ...[
          if (widget.clinical != null && model.canOpenClinical)
            OutlinedButton(
              onPressed: model.busy
                  ? null
                  : () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => ClinicalScreen(
                            repository: widget.clinical!,
                            personalDoses: widget.personalDoses,
                            referenceLibrary: widget.referenceLibrary,
                            prescribing: widget.prescribing,
                            forms: widget.repository,
                            member: widget.member,
                          ),
                        ),
                      );
                      if (mounted) await model.load();
                    },
              child: const Text('Casos clínicos, mediciones y actuaciones'),
            ),
          const SizedBox(height: 20),
          const VetSectionHeader(
            step: 1,
            large: true,
            title: 'Configurar formatos de la clínica',
            subtitle:
                'Aquí el equipo autorizado edita el texto fijo: cláusulas '
                'legales, explicaciones e indicaciones. También configura los '
                'campos que se llenarán al atender. Cada cambio crea una '
                'versión nueva; los documentos firmados conservan la versión '
                'que utilizaron.',
          ),
          if (!model.busy && model.error == null && model.templates.isEmpty)
            Text(
              model.templateKnown && !model.capability('can_read')
                  ? 'Tu cuenta no tiene permiso para consultar plantillas. '
                        'Revisa Permisos y habilitación.'
                  : 'No hay plantillas disponibles. Las plantillas deben '
                        'configurarse y revisarse antes de usarlas.',
            ),
          for (final version in model.templates)
            NeuHeaderCard(
              title: version.schema['title'] as String,
              icon: VetIcons.document,
              color: const Color(0xFFAC8DD5),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      version.clinicId == null
                          ? 'Base de referencia · sin verificar'
                          : 'Copia de clínica · versión ${version.version} · ${version.approved ? 'aprobada para uso por la clínica' : 'pendiente de revisión'}',
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (model.templateKnown
                            ? model.capability('can_read')
                            : model.access.editTemplates)
                          TextButton.icon(
                            onPressed: model.busy || previewing
                                ? null
                                : () => preview(version),
                            icon: const Icon(VetIcons.document),
                            label: const Text('Ver guía de llenado'),
                          ),
                        if (model.canEditTemplates &&
                            (model.templateKnown ||
                                version.clinicId == null ||
                                widget.member.role == ClinicRole.admin ||
                                version.responsibleId == widget.member.userId))
                          TextButton(
                            onPressed: model.busy
                                ? null
                                : () => editor(version),
                            child: Text(
                              version.clinicId == null
                                  ? 'Crear copia / formato propio'
                                  : 'Editar en nueva versión',
                            ),
                          ),
                        if (model.canEditTemplates &&
                            version.clinicId != null &&
                            version.baseVersionId != null &&
                            (model.templateKnown ||
                                widget.member.role == ClinicRole.admin ||
                                version.responsibleId == widget.member.userId))
                          TextButton(
                            onPressed: model.busy
                                ? null
                                : () => editor(version, restore: true),
                            child: const Text(
                              'Restaurar base en versión nueva',
                            ),
                          ),
                        TextButton(
                          onPressed: model.busy ? null : () => history(version),
                          child: const Text('Historial de versiones'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
        ],
        VetSectionHeader(
          step: widget.patient == null ? 2 : 1,
          large: true,
          title: 'Llenar un consentimiento o formato',
          subtitle:
              'Elige una plantilla aprobada y revisa los datos vinculados antes de guardar. Las cláusulas se definen en la plantilla.',
        ),
        if (!model.busy &&
            model.error == null &&
            !model.templates.any(canCreate))
          const Text('No hay formatos aprobados disponibles para llenar.'),
        for (final version in model.templates.where(canCreate))
          VetCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              title: Text(version.schema['title'], style: context.recordTitle),
              subtitle: Text(
                'Versión ${version.version} · aprobada para uso por la clínica',
              ),
              trailing: VetIconBox(
                icon: VetIcons.noteEdit,
                size: 36,
                accent: Theme.of(context).colorScheme.primary,
              ),
              onTap: model.busy ? null : () => create(version),
            ),
          ),
        const SizedBox(height: 20),
        VetSectionHeader(
          step: widget.patient == null ? 3 : 2,
          large: true,
          title: 'Documentos del expediente',
          subtitle:
              'Retoma un borrador, revisa una solicitud pendiente o consulta el PDF original firmado.',
        ),
        if (records.isEmpty && !model.busy && model.error == null)
          const Text('Sin documentos disponibles para tu acceso.'),
        for (final doc in records) ...[
          VetCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: VetIconBox(
                icon: doc.signed ? VetIcons.documentCheck : VetIcons.noteEdit,
                size: 34,
                accent: doc.signed
                    ? const Color(0xFF36BBAA)
                    : const Color(0xFF9981E6),
              ),
              title: Text(
                doc.snapshot['schema']['title'],
                style: context.recordTitle,
              ),
              subtitle: Text(
                [
                  if (widget.patient == null) doc.snapshot['patient']['name'],
                  if (doc.signed)
                    'Firmado · Ver PDF'
                  else if (doc.state == 'draft' &&
                      !model.individualFlow &&
                      (!model.documentsKnown ||
                          doc.snapshot['can_edit'] == true))
                    'Borrador editable'
                  else if (doc.state == 'draft' && !model.individualFlow)
                    'Borrador · Requiere revisión'
                  else
                    formStateLabel(doc.state),
                ].join(' · '),
                style: context.recordDetail,
              ),
              trailing: const Icon(VetIcons.chevronRight),
              onTap: model.busy ? null : () => open(doc),
            ),
          ),
          if (widget.clinical != null &&
              doc.signed &&
              doc.snapshot['schema']['type'] == 'euthanasia')
            TextButton(
              onPressed: model.busy
                  ? null
                  : () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => DeathScreen(
                            repository: widget.clinical!,
                            document: doc,
                            member: widget.member,
                          ),
                        ),
                      );
                    },
              child: const Text('Constatación posterior / correcciones'),
            ),
        ],
      ],
    ),
  );
}
