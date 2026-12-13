import 'package:flutter/material.dart';
import '../../../core/widgets/capture_sheet.dart';
import '../../../vet_ui/vet_icons.dart';

class FarmForm extends StatefulWidget {
  const FarmForm({super.key, required this.species, required this.save});
  final String species;
  final Future<String> Function(Map<String, String>, String) save;

  @override
  State<FarmForm> createState() => _FarmFormState();
}

class _FarmFormState extends State<FarmForm> {
  final name = TextEditingController();
  final identifier = TextEditingController();
  final location = TextEditingController();

  @override
  void dispose() {
    name.dispose();
    identifier.dispose();
    location.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CaptureSheet(
    title: 'Nueva granja · ${widget.species}',
    icon: VetIcons.barn,
    notice: 'Se registrará en tu cuenta y en el espacio activo.',
    fields: (busy) => [
      CaptureTextField(
        controller: name,
        label: 'Nombre de la granja',
        busy: busy,
        required: true,
        maxLength: 80,
      ),
      CaptureTextField(
        controller: identifier,
        label: 'UPP o identificador',
        busy: busy,
        maxLength: 80,
      ),
      CaptureTextField(
        controller: location,
        label: 'Ubicación',
        busy: busy,
        maxLength: 200,
      ),
    ],
    onSave: (operation) => widget.save({
      'name': name.text.trim(),
      'identifier': identifier.text.trim(),
      'location': location.text.trim(),
    }, operation),
    translateError: (error) => error.toString().contains('23505')
        ? 'Ya hay una granja con ese nombre.'
        : 'No se pudo registrar la granja. Revisa la conexión y tus permisos.',
  );
}
