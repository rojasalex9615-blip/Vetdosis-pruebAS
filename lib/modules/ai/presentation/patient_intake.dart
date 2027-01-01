import '../../../core/telemetry/product_usage_consent_panel.dart';
import '../../../core/telemetry/product_usage_service.dart';
import 'package:flutter/material.dart';
import '../../auth/domain/clinic_membership.dart';
import '../../patients/domain/patient_draft.dart';
import '../../patients/domain/patient_models.dart';
import '../../patients/domain/patient_repository.dart';
import '../../patients/presentation/patient_form.dart';

/// A local action, independent of the chat providers and of generated content.
class PatientIntake {
  const PatientIntake({
    required this.repository,
    required this.member,
    required this.current,
    required this.verifyModule,
    required this.navigate,
    required this.session,
  });
  final PatientRepository repository;
  final ClinicMembership member;
  final bool Function() current;
  final Future<bool> Function() verifyModule;
  final Listenable session;
  final void Function(String? patientId) navigate;

  bool get available => PatientAccess(member.role).createPatient && current();

  Future<bool> review(BuildContext context, String input) async {
    if (!available) return false;
    final observe = ProductUsageScope.beginFeature(
      context, UsageFeature.localRecordSaved,
    );
    final draft = PatientDraft.parse(input);
    if (!await verifyModule() || !context.mounted || !available) {
      throw const FormatException('Revisa el acceso a Pacientes.');
    }
    final owners = await repository.owners(member.clinicId);
    bool valid() => context.mounted && available;
    if (!context.mounted ||
        !available ||
        ModalRoute.of(context)?.isCurrent == false) {
      return false;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final id = await openPatientForm(
      context,
      repository: repository,
      clinicId: member.clinicId,
      owners: owners,
      draft: draft,
      workspace: member.displayName,
      stillAllowed: valid,
      verifyModule: verifyModule,
      session: session,
    );
    if (id == null) return false;
    if (context.mounted && available) {
      observe?.call();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Paciente creado.')));
      navigate(id);
    }
    return true;
  }
}

class PatientActions extends StatefulWidget {
  const PatientActions({super.key, required this.intake});
  final PatientIntake intake;
  @override
  State<PatientActions> createState() => _PatientActionsState();
}

class _PatientActionsState extends State<PatientActions> {
  bool expanded = false, busy = false;
  String? error;
  final input = TextEditingController();
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> review() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (await widget.intake.review(context, input.text) && mounted) {
        input.clear();
        expanded = false;
      }
    } on FormatException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'No se pudo abrir el formulario. Revisa tu conexión y permisos.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final access = widget.intake;
    if (!access.available) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            ActionChip(
              avatar: const Icon(Icons.person_add_alt_1, size: 18),
              label: Text(expanded ? 'Cancelar alta' : 'Registrar paciente'),
              onPressed: busy
                  ? null
                  : () => setState(() {
                      expanded = !expanded;
                      if (!expanded) {
                        input.clear();
                        error = null;
                      }
                    }),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () {
                      if (access.available) {
                        input.clear();
                        setState(() => expanded = false);
                        access.navigate(null);
                      }
                    },
              child: const Text('Abrir Pacientes'),
            ),
          ],
        ),
        if (expanded) ...[
          Text(
            'Borrador local · ${access.member.displayName}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const Text(
            'Escribe nombre, especie y sexo, o continúa con el formulario vacío. Estos datos no se envían a la IA.',
          ),
          const SizedBox(height: 8),
          TextField(
            controller: input,
            enabled: !busy,
            maxLength: 360,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Datos para el alta',
              hintText: 'Luna, Canino, hembra, raza: Labrador',
              border: OutlineInputBorder(),
            ),
          ),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          FilledButton.icon(
            icon: const Icon(Icons.fact_check_outlined),
            onPressed: busy ? null : review,
            label: Text(busy ? 'Preparando…' : 'Revisar alta'),
          ),
        ],
      ],
    );
  }
}
