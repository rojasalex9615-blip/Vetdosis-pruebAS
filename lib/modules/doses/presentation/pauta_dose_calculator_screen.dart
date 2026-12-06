import 'package:flutter/material.dart';

import '../../../core/widgets/calculator_surface.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';
import '../domain/manufacturer_pauta.dart';
import '../domain/pauta_dose_plan.dart';
import '../domain/pauta_review_gate.dart';
import '../domain/quantity.dart';
import 'manufacturer_pauta_section.dart';

/// Calcula la dosis de una pauta comercial según el esquema que la ficha
/// declara: proporción por kg, banda de peso, cantidad fija por individuo o
/// concentración en agua/alimento.
///
/// No reescribe la pauta. Si la ficha no permite una regla aritmética, muestra
/// el texto literal y no inventa una dosis.
class PautaDoseCalculatorScreen extends StatefulWidget {
  const PautaDoseCalculatorScreen({
    super.key,
    required this.pauta,
    this.canal = const String.fromEnvironment('APP_CHANNEL'),
  });

  final ManufacturerPauta pauta;

  /// Canal de distribución. Se inyecta para probar el aislamiento; en
  /// producción vale `APP_CHANNEL`.
  final String canal;

  @override
  State<PautaDoseCalculatorScreen> createState() =>
      _PautaDoseCalculatorScreenState();
}

class _PautaDoseCalculatorScreenState extends State<PautaDoseCalculatorScreen> {
  final weight = TextEditingController();
  final volume = TextEditingController();
  final animals = TextEditingController(text: '1');
  final concentration = TextEditingController();
  String? result;
  String? detail;
  String? error;
  int fixedIndex = 0;

  PautaDosePlan get plan =>
      PautaDosePlan.from(widget.pauta, canal: widget.canal);

  @override
  void dispose() {
    weight.dispose();
    volume.dispose();
    animals.dispose();
    concentration.dispose();
    super.dispose();
  }

  Quantity? _quantity(TextEditingController controller, String label) {
    final text = controller.text.trim();
    if (text.isEmpty) return null;
    try {
      final value = Quantity.parse(text);
      if (!value.positive) {
        throw FormatException('$label debe ser mayor que cero.');
      }
      return value;
    } on FormatException catch (e) {
      throw FormatException('$label: ${e.message}');
    }
  }

  void calculate() {
    setState(() {
      result = null;
      detail = null;
      error = null;
    });
    try {
      final current = plan;
      final computed = current.calculate(
        weightKg: current.needsWeight ? _quantity(weight, 'Peso') : null,
        volume: current.needsVolume ? _quantity(volume, 'Cantidad') : null,
        animals: current.needsAnimals ? _quantity(animals, 'Individuos') : null,
        concentration: current.needsConcentration
            ? _quantity(concentration, 'Concentración')
            : null,
        fixedIndex: fixedIndex,
      );
      setState(() {
        result = computed.value;
        detail = computed.detail;
      });
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? helper,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        border: const OutlineInputBorder(),
      ),
      onChanged: (_) => setState(() {
        result = null;
        detail = null;
        error = null;
      }),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!mostrarPautasSinRevisar(widget.canal)) {
      return Scaffold(
        appBar: AppBar(title: const Text('Pauta comercial')),
        body: const Center(child: Text('Pauta no disponible en este canal.')),
      );
    }
    final current = plan;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text('Dosis · ${widget.pauta.productName}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ManufacturerPautaCard(pauta: widget.pauta),
          const SizedBox(height: 8),
          CalculatorSurface(
            id: 'manufacturer',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Esquema detectado: ${current.kind.label}',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(current.note),
                if (current.kind == PautaDoseKind.bands &&
                    current.bands.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Bandas documentadas',
                    style: theme.textTheme.labelLarge,
                  ),
                  for (final band in current.bands)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('• ${band.label} → ${band.amount.display}'),
                    ),
                ],
                const SizedBox(height: 12),
                if (current.needsWeight)
                  _field(
                    weight,
                    'Peso del animal (kg)',
                    helper: current.kind == PautaDoseKind.bands
                        ? 'La calculadora elige la banda que contiene este peso.'
                        : 'La cantidad de la ficha se multiplica por este peso.',
                  ),
                if (current.needsVolume)
                  _field(
                    volume,
                    'Cantidad a preparar (${current.volumeLabel ?? 'litros'})',
                    helper: current.volumeLabel?.contains('tonelada') == true
                        ? 'Ejemplo: 2 para 2 toneladas de alimento.'
                        : 'Ejemplo: 100 para 100 litros de agua o kg de alimento.',
                  ),
                if (current.needsAnimals) ...[
                  if (current.fixedOptions.length > 1)
                    DropdownButtonFormField<int>(
                      initialValue: fixedIndex,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Modalidad de dosis fija de la ficha',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (var i = 0; i < current.fixedOptions.length; i++)
                          DropdownMenuItem(
                            value: i,
                            child: Text(current.fixedOptions[i].display),
                          ),
                      ],
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() {
                          fixedIndex = value;
                          result = null;
                          detail = null;
                          error = null;
                        });
                      },
                    ),
                  const SizedBox(height: 8),
                  _field(
                    animals,
                    'Número de individuos',
                    helper: 'Solo multiplica la cantidad fija; no usa el peso.',
                  ),
                ],
                if (current.needsConcentration)
                  _field(
                    concentration,
                    'Concentración de la presentación (mg/mL)',
                    helper:
                        'Opcional. La dosis en mg se calcula sin este dato; '
                        'añádelo para obtener el volumen en mL.',
                  ),
                const SizedBox(height: 8),
                if (current.canCalculate)
                  FilledButton.icon(
                    onPressed: calculate,
                    icon: const Icon(VetIcons.calculator),
                    label: const Text('Calcular esta pauta'),
                  )
                else
                  const VetNotice(
                    text:
                        'Esta ficha no declara una regla aritmética verificable. '
                        'Consulta el texto literal y transcríbelo en la '
                        'calculadora de empaque si el empaque lo permite.',
                    icon: VetIcons.alertOctagon,
                    kind: VetBadgeKind.danger,
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      error!,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  ),
                if (result != null)
                  Card(
                    margin: const EdgeInsets.only(top: 14),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Resultado', style: theme.textTheme.titleMedium),
                          const SizedBox(height: 6),
                          Text(result!, style: theme.textTheme.headlineSmall),
                          if (detail != null) ...[
                            const SizedBox(height: 6),
                            Text(detail!),
                          ],
                          const SizedBox(height: 10),
                          const Text(
                            'Es aritmética de la pauta del fabricante. No es '
                            'una prescripción. Verifica especie, vía, intervalo, '
                            'contraindicaciones y retiro antes de administrar.',
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
