import 'package:flutter/material.dart';

import 'dose_math_tools.dart';

/// Each mathematical operation opens as its own route with one fixed mode.
class DoseMathMenu extends StatelessWidget {
  const DoseMathMenu({
    super.key,
    this.onChoosePatient,
    this.visualReference = false,
    this.embedded = false,
  });

  final Future<void> Function()? onChoosePatient;
  final bool visualReference;
  final bool embedded;

  static const descriptions = <DoseMathMode, String>{
    DoseMathMode.concentration:
        'Calcula mL con peso, dosis indicada y concentración del producto.',
    DoseMathMode.ruleOfThree:
        'Escala un volumen indicado para un peso de referencia.',
    DoseMathMode.perAnimal:
        'Calcula una cantidad fija por individuo y número de animales.',
    DoseMathMode.internationalUnits:
        'Calcula el volumen a partir de UI y volumen final reconstituido.',
    DoseMathMode.conversion: 'Convierte cantidades entre unidades métricas.',
  };

  @override
  Widget build(BuildContext context) => ListView(
    shrinkWrap: embedded,
    physics: embedded ? const NeverScrollableScrollPhysics() : null,
    padding: const EdgeInsets.all(16),
    children: [
      Text(
        'Operaciones de dosis',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      const Text(
        'Elige una operación. Los parámetros clínicos se introducen y revisan en su propia pantalla.',
      ),
      const SizedBox(height: 16),
      for (final mode in DoseMathMode.values)
        Card(
          child: ListTile(
            title: Text(mode.label),
            subtitle: Text(descriptions[mode]!),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: Text(mode.label)),
                  body: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: DoseMathTools(
                      initialMode: mode,
                      showModeSelector: false,
                      showHeading: false,
                      visualReference: visualReference,
                      onChoosePatient: onChoosePatient,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
