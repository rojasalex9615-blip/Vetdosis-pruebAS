import '../../../core/widgets/glass_surface.dart';
import '../../../core/widgets/workspace_panel.dart';

import 'package:flutter/material.dart';

import '../../../vet_ui/vet_icons.dart';

enum CalculationQuickAction {
  priceScanner(
    'Escáner de precios',
    'Lee un código para consultar el producto y su precio en inventario',
    VetIcons.barcode,
  ),
  scanner(
    'Escanear y revisar etiqueta',
    'Confirma los datos antes de trasladarlos al cálculo',
    VetIcons.documentScan,
  ),
  arithmetic(
    'Operaciones de dosis',
    'Volumen, regla de tres, reconstitución, UI y conversiones',
    VetIcons.calculator,
  ),
  rapidDose(
    'Dosis rápida',
    'Especie, principio activo, indicación y peso',
    VetIcons.pills,
  ),
  commercial(
    'Cálculo de dosis avanzado',
    'Introduce los datos de una pauta o consulta el empaque del fabricante',
    VetIcons.medicineBottle,
  ),
  activeIngredient(
    'Por principio activo',
    'Especie, principio activo, pauta y peso',
    VetIcons.pills,
  ),
  clinicalTools(
    'Calculadoras clínicas',
    'Fluidoterapia, CRI y otras herramientas clínicas',
    VetIcons.flask,
  );

  const CalculationQuickAction(this.title, this.description, this.icon);
  final String title, description;
  final IconData icon;
}

Future<CalculationQuickAction?> showCalculationQuickActions(
  BuildContext context, {
  required Set<CalculationQuickAction> actions,
}) {
  final theme = Theme.of(context);
  final neu = theme.extension<WorkspaceStyle>()?.neumorphic == true;
  final dark = theme.brightness == Brightness.dark;
  return showModalBottomSheet<CalculationQuickAction>(
    context: context,
    isScrollControlled: true,
    useSafeArea: neu,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: neu ? (dark ? .30 : .20) : .35),
    builder: (context) {
      final panel = GlassSurface(
        padding: EdgeInsets.zero,
        radius: 28,
        floating: neu,
        child: SafeArea(
          top: !neu,
          bottom: !neu,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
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
      if (!neu) return panel;
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: panel,
        ),
      );
    },
  );
}
