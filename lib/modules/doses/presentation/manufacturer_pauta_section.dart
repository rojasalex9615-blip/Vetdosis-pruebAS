import '../../../core/widgets/species_icons.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../domain/manufacturer_pauta.dart';
import '../../../vet_ui/vet_components.dart';
import '../../../vet_ui/vet_icons.dart';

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

  /// Abre la calculadora de esta pauta. Solo se pasa cuando el perfil y el
  /// canal permiten calcularla; sin callback la ficha queda en solo lectura.
  final VoidCallback? onCalculate;

  String get _ruleNote {
    if (pauta.hasAlternativeDoseBases) {
      return 'Dos modalidades distintas: por kg de peso corporal (PC) o por individuo, independiente del peso.';
    }
    return switch (pauta.rule) {
      PautaRule.proportionalToWeight => 'Proporcional al peso',
      PautaRule.fixedPerAnimal =>
        'Dosis fija por individuo, independiente del peso. En Cálculo rápido elige Dosis fija por individuo.',
      PautaRule.weightBands =>
        'Bandas de peso: requiere su propia tabla, no es proporcional.',
      PautaRule.waterFeed =>
        'Va en agua o alimento: requiere la regla de consumo.',
      PautaRule.vaccination =>
        'Esquema vacunal: no es una dosis proporcional simple.',
      PautaRule.other => 'Regla especial: revisa el texto literal.',
      PautaRule.unspecified => 'La fuente no clasifica la regla.',
    };
  }

  /// Indica a qué calculadora pertenece la pauta. El nombre comercial y la
  /// posología del empaque van a la calculadora de empaque; la dosis en masa
  /// por kg (mg/kg) va a la calculadora por agente farmacéutico.
  String get _calculatorNote {
    if (pauta.hasAlternativeDoseBases) {
      return 'Revisa la cantidad correspondiente a cada modalidad. Para la dosis por individuo usa Dosis fija por individuo; no se precargan juntas las cantidades ni sus rangos.';
    }
    if (pauta.rule != PautaRule.proportionalToWeight) {
      return 'Calculadora: no aplica (la regla no es proporcional al peso).';
    }
    return switch (pauta.calculator) {
      PautaCalculator.package =>
        'Calculadora: dosis de empaque (volumen, tableta o sobre por kg).',
      PautaCalculator.agent =>
        'Calculadora: agente farmacéutico (dosis en mg/kg).',
      null =>
        'Calculadora: la unidad no permite una regla proporcional fiable.',
    };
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
                icon: const Icon(VetIcons.calculator),
                label: const Text('Calcular esta pauta'),
              ),
            ],
            if (pauta.interval.isNotEmpty) Text('Intervalo: ${pauta.interval}'),
            if (pauta.duration.isNotEmpty) Text('Duración: ${pauta.duration}'),
            if (pauta.withdrawal.isNotEmpty)
              Text('Retiro: ${pauta.withdrawal}'),
            if (pauta.contraindications.isNotEmpty)
              VetNotice(
                text: 'Contraindicaciones: ${pauta.contraindications}',
                icon: VetIcons.alertOctagon,
                kind: VetBadgeKind.warning,
              ),
            if (pauta.discrepancies.isNotEmpty &&
                pauta.discrepancies.toLowerCase() != 'ninguna')
              VetNotice(
                text: 'Discrepancias: ${pauta.discrepancies}',
                icon: VetIcons.alertOctagon,
                kind: VetBadgeKind.warning,
              ),
            const SizedBox(height: 6),
            const VetNotice(
              text: 'Dato en revisión, no usar en pacientes',
              icon: VetIcons.alertOctagon,
              kind: VetBadgeKind.danger,
            ),
            Text('Estado de la fuente: ${pauta.state}'),
            if (pauta.warnings.isNotEmpty)
              VetNotice(
                text: 'Revisar integridad: ${pauta.warnings.join(' · ')}',
                icon: VetIcons.alertOctagon,
                kind: VetBadgeKind.danger,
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

  /// Abre la calculadora de una pauta concreta.
  final void Function(ManufacturerPauta pauta)? onCalculate;

  /// Decide, pauta por pauta, si el perfil y el canal pueden calcularla.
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
