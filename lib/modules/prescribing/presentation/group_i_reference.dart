import 'package:flutter/material.dart';

/// Companion to the project's original Group I page, not an official export.
class GroupIReferenceButton extends StatelessWidget {
  const GroupIReferenceButton({super.key});

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    icon: const Icon(Icons.fact_check_outlined),
    label: const Text('Campos del formato de Grupo I'),
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .86,
        child: const _GroupIReferenceSheet(),
      ),
    ),
  );
}

class _GroupIReferenceSheet extends StatelessWidget {
  const _GroupIReferenceSheet();

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        Text('Grupo I · Anexo 5', style: style.headlineSmall),
        const SizedBox(height: 8),
        const Text(
          'Referencia no oficial del formato guardado en VetDosis. '
          'La hoja distingue el periodo y las unidades de producción. '
          'Abrirla no clasifica un medicamento ni autoriza una receta.',
        ),
        const SizedBox(height: 20),
        Text('Encabezado del responsable', style: style.titleMedium),
        const Text(
          'Nombre, cédula, clave de aprobación, periodo y firma del MVZ.',
        ),
        const SizedBox(height: 14),
        Text('Por unidad de producción', style: style.titleMedium),
        const Text(
          'Registro asignado por el MVZ; nombre, dirección y número de UPP.',
        ),
        const SizedBox(height: 14),
        Text('Por tratamiento', style: style.titleMedium),
        const Text(
          'Folio de receta cuantificada, producto comercial y registro sanitario, '
          'presentación, lote, unidades utilizadas, especie y fin zootécnico, '
          'identificación del animal o grupo, dosificación aplicada, '
          'días de tratamiento y retiro.',
        ),
        const SizedBox(height: 14),
        Text('Observaciones', style: style.titleMedium),
        const Text(
          'Anota incidencias o aclaraciones sin alterar el registro original.',
        ),
        const SizedBox(height: 20),
        Text('Qué ya recupera VetDosis', style: style.titleMedium),
        const Text(
          'El corte de consulta conserva el periodo, paciente, producto, '
          'presentación, lote, cantidad y unidad de la aplicación, y el folio '
          'si está vinculado. Deja por verificar los campos que no estén '
          'documentados: no sustituyas identificación animal por el nombre '
          'del paciente ni días de tratamiento o retiro por valores inferidos.',
        ),
        const SizedBox(height: 20),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar referencia'),
        ),
      ],
    );
  }
}
