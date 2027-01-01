import '../../../core/widgets/glass_surface.dart';
import '../../../vet_ui/vet_icons.dart';
import '../../../core/widgets/access_dialog_title.dart';
import '../../../vet_ui/record_typography.dart';
import 'package:flutter/material.dart';

Future<String?> requestBackupPassword(
  BuildContext context, {
  required bool creating,
}) => showGlassDialog<String>(
  context: context,
  barrierDismissible: false,
  builder: (_) => _BackupPasswordDialog(creating: creating),
);

class _BackupPasswordDialog extends StatefulWidget {
  const _BackupPasswordDialog({required this.creating});
  final bool creating;
  @override
  State<_BackupPasswordDialog> createState() => _BackupPasswordDialogState();
}

class _BackupPasswordDialogState extends State<_BackupPasswordDialog> {
  final password = TextEditingController(),
      confirmation = TextEditingController();
  bool revealPassword = false, revealConfirmation = false;
  InputDecoration decoration(String label, bool visible, VoidCallback toggle) =>
      InputDecoration(
        labelText: label,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        errorMaxLines: 4,
        suffixIcon: IconButton(
          tooltip: visible ? 'Ocultar contraseña' : 'Mostrar contraseña',
          onPressed: toggle,
          icon: Icon(visible ? VetIcons.eyeOff : VetIcons.eye),
        ),
      );
  final form = GlobalKey<FormState>();
  @override
  void dispose() {
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    title: AccessDialogTitle(
      widget.creating ? 'Proteger respaldo' : 'Abrir respaldo protegido',
      widget.creating ? VetIcons.lock : VetIcons.lockOpen,
    ),
    scrollable: true,
    content: Form(
      key: form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.creating
                ? 'Guarda esta contraseña fuera de la app. No la almacenamos y no podemos recuperarla si la pierdes.'
                : 'La contraseña se utiliza en este dispositivo para abrir el archivo.',
            style: context.recordDetail,
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: password,
            obscureText: !revealPassword,
            autocorrect: false,
            enableSuggestions: false,
            decoration: decoration(
              'Contraseña del respaldo',
              revealPassword,
              () => setState(() => revealPassword = !revealPassword),
            ),
            validator: (v) =>
                v == null ||
                    v.length > 1024 ||
                    (widget.creating ? v.trim().length < 12 : v.isEmpty)
                ? (widget.creating
                      ? 'Usa al menos 12 caracteres'
                      : 'Ingresa la contraseña')
                : null,
          ),
          if (widget.creating) const SizedBox(height: 16),
          if (widget.creating)
            TextFormField(
              controller: confirmation,
              obscureText: !revealConfirmation,
              autocorrect: false,
              enableSuggestions: false,
              decoration: decoration(
                'Confirma la contraseña',
                revealConfirmation,
                () => setState(() => revealConfirmation = !revealConfirmation),
              ),
              validator: (v) =>
                  v == password.text ? null : 'Las contraseñas no coinciden',
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (form.currentState!.validate()) {
            Navigator.pop(context, password.text);
          }
        },
        child: Text(widget.creating ? 'Proteger' : 'Abrir'),
      ),
    ],
  );
}
