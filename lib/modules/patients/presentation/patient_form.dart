import '../../../vet_ui/vet_theme.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../vet_ui/clinical_panel.dart';
import '../domain/patient_draft.dart';
import '../domain/patient_repository.dart';
import '../../core/domain/plan_errors.dart';
import '../../core/presentation/unsaved_form_scope.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import '../domain/patient_models.dart';
import 'patient_view_model.dart';

class PatientForm extends StatefulWidget {
  const PatientForm({
    super.key,
    required this.owners,
    required this.save,
    this.draft,
    this.workspace,
  });
  final PatientDraft? draft;
  final String? workspace;
  final List<VetOwner> owners;
  final Future<String?> Function(
    Map<String, dynamic>,
    Map<String, dynamic>?,
    String,
  )
  save;
  @override
  State<PatientForm> createState() => _PatientFormState();
}

class _PatientFormState extends State<PatientForm> {
  final fields = {
    for (final key in [
      'name',
      'species',
      'breed',
      'birth_date',
      'owner_name',
      'phone',
      'email',
      'address',
    ])
      key: TextEditingController(),
  };
  String sex = 'sin especificar', ownerMode = 'pending';
  String? ownerId, error;
  final exit = FormExitController();
  bool get dirty =>
      fields.values.any((c) => c.text.isNotEmpty) ||
      sex != 'sin especificar' ||
      ownerMode != 'pending' ||
      ownerId != null;
  @override
  void initState() {
    super.initState();
    final draft = widget.draft;
    if (draft != null) {
      fields['name']!.text = draft.name;
      fields['species']!.text = draft.species;
      fields['breed']!.text = draft.breed;
      sex = draft.sex;
    }
    for (final c in fields.values) {
      c.addListener(() {
        if (mounted) setState(() {});
      });
    }
  }

  bool busy = false;
  String operationId = newOperationId();
  String? attempted;
  @override
  void dispose() {
    exit.dispose();
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      String value(String key) => fields[key]!.text.trim();
      final patient = <String, dynamic>{
        'name': textField(
          {'name': value('name')},
          'name',
          required: true,
          max: 120,
        ),
        'species': textField(
          {'species': value('species')},
          'species',
          required: true,
          max: 120,
        ),
        'breed': value('breed'),
        'sex': sex,
        'birth_date': value('birth_date').isEmpty
            ? null
            : calendarDate(value('birth_date')),
      };
      if (ownerMode == 'existing') {
        if (ownerId == null) {
          throw const FormatException('Selecciona el tutor.');
        }
        patient['owner_id'] = ownerId;
      }
      final owner = ownerMode == 'new'
          ? <String, dynamic>{
              'name': textField(
                {'name': value('owner_name')},
                'name',
                required: true,
                max: 200,
              ),
              'phone': value('phone'),
              'email': value('email'),
              'address': value('address'),
            }
          : null;
      final fingerprint = jsonEncode([patient, owner]);
      if (attempted != null && attempted != fingerprint) {
        operationId = newOperationId();
      }
      attempted = fingerprint;
      final problem = await widget.save(patient, owner, operationId);
      if (!mounted) return;
      if (problem == null) {
        exit.close(context, true);
        return;
      }
      setState(() => error = problem);
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message.toString());
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget input(String key, String label, {String? helper}) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextField(
      enabled: !busy,
      controller: fields[key],
      keyboardType: switch (key) {
        'phone' => TextInputType.phone,
        'email' => TextInputType.emailAddress,
        _ => TextInputType.text,
      },
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: Theme.of(context).colorScheme.surface,
        helperText: helper,
        helperMaxLines: 3,
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => UnsavedFormScope(
    controller: exit,
    dirty: dirty,
    busy: busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Nuevo paciente')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.draft != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                'Borrador · ${widget.workspace}\nRevisa los datos. Solo se guardan al tocar «Confirmar y crear paciente».',
              ),
            ),
          ClinicalPanel(
            'Datos del paciente',
            VetIcons.paw,
            accent: VetColors.brandSky,
            children: [
              input('name', 'Nombre del paciente'),
              input('species', 'Especie'),
              input('breed', 'Raza (opcional)'),
              DropdownButtonFormField<String>(
                initialValue: sex,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Sexo'),
                items: const [
                  DropdownMenuItem(
                    value: 'sin especificar',
                    child: Text('Sin especificar'),
                  ),
                  DropdownMenuItem(value: 'hembra', child: Text('Hembra')),
                  DropdownMenuItem(value: 'macho', child: Text('Macho')),
                ],
                onChanged: busy ? null : (v) => setState(() => sex = v ?? sex),
              ),
              const SizedBox(height: 16),
              input(
                'birth_date',
                'Fecha de nacimiento',
                helper: 'Opcional · AAAA-MM-DD',
              ),
            ],
          ),
          ClinicalPanel(
            'Tutor y contacto',
            VetIcons.user,
            accent: VetColors.lilac,
            children: [
              DropdownButtonFormField<String>(
                initialValue: ownerMode,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Vinculación'),
                items: const [
                  DropdownMenuItem(
                    value: 'pending',
                    child: Text('Pendiente de capturar'),
                  ),
                  DropdownMenuItem(
                    value: 'existing',
                    child: Text('Tutor ya registrado'),
                  ),
                  DropdownMenuItem(
                    value: 'new',
                    child: Text('Registrar tutor nuevo'),
                  ),
                ],
                onChanged: busy
                    ? null
                    : (v) => setState(() => ownerMode = v ?? ownerMode),
              ),
              if (ownerMode != 'pending') const SizedBox(height: 16),
              if (ownerMode == 'existing')
                DropdownButtonFormField<String>(
                  initialValue: ownerId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Tutor registrado',
                  ),
                  items: widget.owners
                      .map(
                        (o) => DropdownMenuItem(
                          value: o.id,
                          child: Text(o.name, overflow: TextOverflow.ellipsis),
                        ),
                      )
                      .toList(),
                  onChanged: busy ? null : (v) => setState(() => ownerId = v),
                ),
              if (ownerMode == 'new') ...[
                input('owner_name', 'Nombre del tutor'),
                input(
                  'phone',
                  'Teléfono internacional',
                  helper:
                      'Opcional · Incluye el prefijo del país, por ejemplo +52.',
                ),
                input('email', 'Correo (opcional)'),
                input('address', 'Dirección (opcional)'),
              ],
            ],
          ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy ? null : save,
            child: Text(
              busy
                  ? 'Guardando…'
                  : widget.draft == null
                  ? 'Crear paciente'
                  : 'Confirmar y crear paciente',
            ),
          ),
        ],
      ),
    ),
  );
}

/// Both manual and assisted entry use the same write path and operation ID.
Future<String?> openPatientForm(
  BuildContext context, {
  required PatientRepository repository,
  required String clinicId,
  required List<VetOwner> owners,
  PatientDraft? draft,
  String? workspace,
  bool Function()? stillAllowed,
  Future<bool> Function()? verifyModule,
  Listenable? session,
}) async {
  String? created;
  final theme = Theme.of(context);
  final saved = await Navigator.push<bool>(
    context,
    MaterialPageRoute<bool>(
      builder: (_) {
        final form = Theme(
          data: theme,
          child: PatientForm(
            owners: owners,
            draft: draft,
            workspace: workspace,
            save: (patient, owner, operation) async {
              try {
                if ((stillAllowed != null && !stillAllowed()) ||
                    (verifyModule != null && !await verifyModule()) ||
                    (stillAllowed != null && !stillAllowed())) {
                  return 'Cambió la cuenta o el acceso a Pacientes. Vuelve a entrar.';
                }
                created = await repository.createPatient(
                  clinicId,
                  patient,
                  owner,
                  operation,
                );
                return null;
              } on FormatException catch (e) {
                return e.message.toString();
              } catch (e) {
                return planActionError(e) ??
                    'No se pudo guardar. Revisa conexión y permisos; '
                        'puedes reintentar con este formulario sin duplicar el registro.';
              }
            },
          ),
        );
        if (session == null || stillAllowed == null) return form;
        return ListenableBuilder(
          listenable: session,
          builder: (_, child) => stillAllowed()
              ? child!
              : Scaffold(
                  appBar: AppBar(),
                  body: const Center(
                    child: Text('Cambió el acceso. Vuelve a abrir Pacientes.'),
                  ),
                ),
          child: form,
        );
      },
    ),
  );
  return saved == true ? created : null;
}
