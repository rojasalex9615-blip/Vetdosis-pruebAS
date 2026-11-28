import 'quantity.dart';

/// Reviewed inputs for arithmetic only; never a prescription or verified dose.
class DoseMathSeed {
  const DoseMathSeed({
    this.weight = '',
    this.dose = '',
    this.concentration = '',
    this.sourceText = '',
    this.patientName,
    this.recordedWeight = false,
  });
  final String weight, dose, concentration, sourceText;
  final String? patientName;
  final bool recordedWeight;
}

/// Suggestions remain unconfirmed until a person reviews the source and units.
/// Ranges, percentages, multiple values and ambiguous grouping remain blank.
DoseMathSeed suggestDoseMathInputs(String text) {
  String? decimal(String raw) {
    if (RegExp(r'^[1-9]\d{0,2}[.,]\d{3}$').hasMatch(raw)) return null;
    try {
      final q = Quantity.parse(raw);
      return q.positive ? raw.replaceAll(',', '.') : null;
    } on FormatException {
      return null;
    }
  }

  bool bounded(RegExpMatch m) {
    if (m.start == 0) return true;
    if (RegExp(r'[\d.,]').hasMatch(text[m.start - 1])) return false;
    final prefix = text.substring(m.start > 14 ? m.start - 14 : 0, m.start);
    if (RegExp(r'[\d.,]\s*[,.]\s*$').hasMatch(prefix)) return false;
    return !RegExp(
      r'(?:[\d.,]\s*(?:-|–|—|a)|-)\s*$',
      caseSensitive: false,
    ).hasMatch(prefix);
  }

  final dosePattern = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*mg\s*/\s*kg(?!\s*/|\w)',
    caseSensitive: false,
  );
  final concentrations = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*(mg|g)\s*/\s*(\d+(?:[.,]\d+)?)?\s*(ml|cc)\b',
    caseSensitive: false,
  ).allMatches(text).toList();
  final doses = dosePattern.allMatches(text).toList();
  final weights = RegExp(
    r'peso\s+(?:del\s+)?paciente\s*[:=]?\s*(\d+(?:[.,]\d+)?)\s*kg\b',
    caseSensitive: false,
  ).allMatches(text).toList();
  String concentration = '';
  if (concentrations.length == 1 && bounded(concentrations.single)) {
    final m = concentrations.single;
    final mass = decimal(m.group(1)!);
    final volume = decimal(m.group(3) ?? '1');
    if (mass != null && volume != null) {
      final factor = Quantity.parse(
        m.group(2)!.toLowerCase() == 'g' ? '1000' : '1',
      );
      final ratio = Quantity.parse(mass) * factor / Quantity.parse(volume);
      if ((ratio.n * BigInt.from(10).pow(9)) % ratio.d == BigInt.zero) {
        concentration = ratio.display(places: 9);
      }
    }
  }
  return DoseMathSeed(
    weight: weights.length == 1
        ? (decimal(weights.single.group(1)!) ?? '')
        : '',
    dose: doses.length == 1 && bounded(doses.single)
        ? (decimal(doses.single.group(1)!) ?? '')
        : '',
    concentration: concentration,
    sourceText: text,
  );
}
