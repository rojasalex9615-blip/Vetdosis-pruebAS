import '../../../core/widgets/species_icons.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../domain/manufacturer_pauta.dart';
import '../domain/pauta_dose_plan.dart';

/// Ficha de una pauta documentada por el fabricante.
///
/// El texto literal manda. La regla estructurada solo se usa para decidir si la
/// calculadora proporcional puede precargarse; nunca para reescribir la dosis.
class ManufacturerPautaCard extends StatelessWidget {
  const ManufacturerPautaCard({
    super.key,
    required this.pauta,
    this.onCalculate,
  });
  final ManufacturerPauta pauta;
  final VoidCallback? onCalculate;

  String get _ruleNote {
    if (pauta.hasAlternativeDoseBases) {
      return 'Dos modalidades distintas: por kg de peso corporal (PC) o por individuo, independiente del peso.';
    }
    return switch (pauta.rule) {
      PautaRule.proportionalToWeight when pauta.weightReference == null =>
        'Proporcional, pero la referencia no declara un peso en kg inequívoco; no se precarga.',
      PautaRule.proportionalToWeight => 'Proporcional al peso',
      PautaRule.fixedPerAnimal =>
        'Dosis fija por individuo, independiente del peso. La calculadora multiplica por el número de individuos.',
      PautaRule.weightBands =>
        'Bandas de peso: la calculadora elige la banda que contiene el peso.',
      PautaRule.waterFeed =>
        'Va en agua o alimento: la calculadora multiplica por los litros o kilos preparados.',
      PautaRule.vaccination =>
        'Esquema vacunal: cantidad fija por individuo; revisa las dosis de refuerzo.',
      PautaRule.other => 'Regla especial: revisa el texto literal.',
      PautaRule.unspecified => 'La fuente no clasifica la regla.',
    };
  }

  /// Indica a qué calculadora pertenece la pauta. El nombre comercial y la
  /// posología del empaque van a la calculadora de empaque; la dosis en masa
  /// por kg (mg/kg) va a la calculadora por agente farmacéutico.
  String get _calculatorNote {
    if (pauta.hasAlternativeDoseBases) {
      return 'Revisa la cantidad correspondiente a cada modalidad. La calculadora conserva la modalidad elegida y no mezcla cantidades.';
    }
    final plan = PautaDosePlan.from(pauta);
    if (!plan.canCalculate) {
      return 'Calculadora: no hay una regla aritmética verificable; usa el texto literal.';
    }
    return 'Calculadora: ${plan.kind.label}.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ref = pauta.weightReference;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              pauta.productName,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            if (pauta.manufacturer.isNotEmpty)
              Text(pauta.manufacturer, style: theme.textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(pauta.presentation),
            const SizedBox(height: 4),
            Text('Especie: ${pauta.species}'),
            SpeciesIcons(species: [pauta.species]),
            if (pauta.route.isNotEmpty) Text('Vía: ${pauta.route}'),
            if (pauta.ingredients.isNotEmpty)
              Text('Principios activos: ${pauta.ingredients}'),
            const SizedBox(height: 8),
            Text('Posología literal', style: theme.textTheme.labelLarge),
            SelectableText(pauta.literal),
            const SizedBox(height: 8),
            if (ref != null)
              Text('Referencia: ${ref.amount} ${ref.unit} ${ref.text}')
            else if (pauta.doseReference.isNotEmpty)
              Text('Referencia: ${pauta.doseReference}'),
            Text(_ruleNote, style: theme.textTheme.bodySmall),
            Text(_calculatorNote, style: theme.textTheme.bodySmall),
            if (onCalculate != null) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: onCalculate,
                icon: const Icon(Icons.calculate_outlined),
                label: Text(switch (PautaDosePlan.from(pauta).kind) {
                  PautaDoseKind.fixed => 'Calcular dosis fija',
                  PautaDoseKind.bands => 'Calcular por banda de peso',
                  PautaDoseKind.waterFeed => 'Calcular en agua/alimento',
                  PautaDoseKind.vaccination => 'Calcular esquema vacunal',
                  PautaDoseKind.proportional =>
                    pauta.calculator == PautaCalculator.agent
                        ? 'Calcular dosis del fabricante'
                        : 'Calcular esta pauta',
                  PautaDoseKind.manual => 'Ver pauta sin cálculo automático',
                }),
              ),
            ],
            if (pauta.interval.isNotEmpty) Text('Intervalo: ${pauta.interval}'),
            if (pauta.duration.isNotEmpty) Text('Duración: ${pauta.duration}'),
            if (pauta.applications.isNotEmpty)
              Text('Aplicaciones: ${pauta.applications}'),
            if (pauta.repeatConditions.isNotEmpty)
              Text('Repetición: ${pauta.repeatConditions}'),
            if (pauta.ageWeightLimits.isNotEmpty)
              Text('Límites de edad/peso: ${pauta.ageWeightLimits}'),
            if (pauta.tabletSplit.isNotEmpty)
              Text('Fracción de tableta: ${pauta.tabletSplit}'),
            if (pauta.siteMax.isNotEmpty)
              Text('Máximo por sitio: ${pauta.siteMax}'),
            if (pauta.withdrawal.isNotEmpty)
              Text('Retiro: ${pauta.withdrawal}'),
            if (pauta.contraindications.isNotEmpty)
              Text('Contraindicaciones: ${pauta.contraindications}'),
            if (pauta.discrepancies.isNotEmpty &&
                pauta.discrepancies.toLowerCase() != 'ninguna')
              Text('Discrepancias: ${pauta.discrepancies}'),
            const SizedBox(height: 6),
            Text(
              'Estado: ${pauta.state} · sin verificar en la clínica',
              style: theme.textTheme.bodySmall,
            ),
            if (pauta.warnings.isNotEmpty)
              Text(
                'Revisar integridad: ${pauta.warnings.join(' · ')}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            if (pauta.evidenceUrl.isNotEmpty)
              TextButton(
                onPressed: () => launchUrl(
                  Uri.parse(pauta.evidenceUrl),
                  mode: LaunchMode.externalApplication,
                ),
                child: const Text('Abrir fuente de la pauta'),
              ),
          ],
        ),
      ),
    );
  }
}

/// Lista de pautas del producto. Si no hay ninguna, avisa sin inventar nada.
class ManufacturerPautaSection extends StatelessWidget {
  const ManufacturerPautaSection({
    super.key,
    required this.pautas,
    this.onCalculate,
    this.canOpenPauta,
  });
  final List<ManufacturerPauta> pautas;
  final void Function(ManufacturerPauta pauta)? onCalculate;
  final bool Function(ManufacturerPauta pauta)? canOpenPauta;

  @override
  Widget build(BuildContext context) {
    if (pautas.isEmpty) {
      return const Text(
        'Sin pauta estructurada para esta ficha. Usa la posología del empaque.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${pautas.length} pauta(s) documentada(s) por el fabricante',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const Text(
          'Datos de investigación (Grok) aún sin validación clínica en la clínica. '
          'El texto literal es la fuente; la calculadora solo precarga reglas proporcionales al peso.',
        ),
        const SizedBox(height: 8),
        for (final pauta in pautas)
          ManufacturerPautaCard(
            pauta: pauta,
            onCalculate:
                onCalculate == null || !(canOpenPauta?.call(pauta) ?? true)
                ? null
                : () => onCalculate!(pauta),
          ),
      ],
    );
  }
}
