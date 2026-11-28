import 'package:flutter/material.dart';
import '../../../vet_ui/vet_icons.dart';

enum CalculationQuickAction {
  scanner(
    'Escanear y revisar etiqueta',
    'Confirma los datos antes de trasladarlos al cálculo',
    VetIcons.documentScan,
  ),
  arithmetic(
    'Cálculo rápido',
    'Peso, dosis indicada y concentración; también conversiones',
    VetIcons.calculator,
  ),
  commercial(
    'Por nombre comercial',
    'Consulta la pauta y presentación de la marca',
    VetIcons.medicineBottle,
  ),
  activeIngredient(
    'Por principio activo',
    'Consulta el catálogo bibliográfico y sus fuentes',
    VetIcons.pills,
  ),
  patientWeight(
    'Paciente y peso registrado',
    'Revisa el peso guardado y su vigencia',
    VetIcons.userSearch,
  );

  const CalculationQuickAction(this.title, this.description, this.icon);
  final String title, description;
  final IconData icon;
}

Future<CalculationQuickAction?> showCalculationQuickActions(
  BuildContext context, {
  required Set<CalculationQuickAction> actions,
}) => showModalBottomSheet<CalculationQuickAction>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Accesos de cálculo',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (final action in CalculationQuickAction.values)
            if (actions.contains(action))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(action.icon),
                title: Text(action.title),
                subtitle: Text(
                  action.description,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                onTap: () => Navigator.pop(context, action),
              ),
        ],
      ),
    ),
  ),
);
