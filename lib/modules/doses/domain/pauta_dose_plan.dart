import 'commercial_package_dose.dart';
import 'manufacturer_pauta.dart';
import 'pauta_review_gate.dart';
import 'quantity.dart';

/// Esquema de dosificación que la ficha del fabricante permite calcular.
enum PautaDoseKind {
  proportional('proporcional al peso'),
  fixed('dosis fija por individuo'),
  bands('bandas de peso'),
  waterFeed('agua o alimento'),
  vaccination('esquema vacunal'),
  manual('solo transcripción');

  const PautaDoseKind(this.label);
  final String label;
}

class PautaDoseAmount {
  const PautaDoseAmount({
    required this.text,
    required this.unit,
    this.low,
    this.high,
  });

  final String text;
  final String unit;
  final Quantity? low;
  final Quantity? high;

  bool get isRange => low != null && high != null && high!.compareTo(low!) != 0;
  bool get isNumeric => low != null;

  String get display => text.trim().isEmpty ? unit : '$text $unit';
}

class PautaDoseBand {
  const PautaDoseBand({
    required this.label,
    required this.amount,
    this.min,
    this.max,
    this.minExclusive = false,
    this.maxExclusive = false,
  });

  final String label;
  final PautaDoseAmount amount;
  final Quantity? min;
  final Quantity? max;
  final bool minExclusive;
  final bool maxExclusive;

  bool contains(Quantity weight) {
    if (min != null) {
      final cmp = weight.compareTo(min!);
      if (cmp < 0 || (cmp == 0 && minExclusive)) return false;
    }
    if (max != null) {
      final cmp = weight.compareTo(max!);
      if (cmp > 0 || (cmp == 0 && maxExclusive)) return false;
    }
    return true;
  }
}

class PautaDoseRatio {
  const PautaDoseRatio({
    required this.low,
    required this.high,
    required this.perKg,
    required this.unit,
    required this.text,
  });

  final Quantity low;
  final Quantity high;
  final Quantity perKg;
  final String unit;
  final String text;

  bool get isRange => high.compareTo(low) != 0;
}

class PautaDoseResult {
  const PautaDoseResult({
    required this.title,
    required this.value,
    required this.detail,
  });

  final String title;
  final String value;
  final String detail;
}

/// Interpreta una pauta comercial sin convertirla a una regla que no declara.
///
/// El texto literal sigue siendo la fuente. Este plan solo aplica la aritmética
/// que la propia ficha permite: proporción por kg, tabla de bandas, cantidad
/// fija por individuo o concentración en agua/alimento.
class PautaDosePlan {
  const PautaDosePlan({
    required this.pauta,
    required this.kind,
    required this.note,
    this.ratio,
    this.bands = const [],
    this.fixedOptions = const [],
    this.waterFeedAmount,
    this.waterFeedPer,
    this.volumeLabel,
  });

  final ManufacturerPauta pauta;
  final PautaDoseKind kind;
  final String note;
  final PautaDoseRatio? ratio;
  final List<PautaDoseBand> bands;
  final List<PautaDoseAmount> fixedOptions;
  final PautaDoseAmount? waterFeedAmount;
  final Quantity? waterFeedPer;
  final String? volumeLabel;

  bool get canCalculate => switch (kind) {
    PautaDoseKind.proportional => ratio != null,
    PautaDoseKind.bands => bands.isNotEmpty,
    PautaDoseKind.waterFeed => waterFeedAmount != null && volumeLabel != null,
    PautaDoseKind.fixed || PautaDoseKind.vaccination => fixedOptions.isNotEmpty,
    PautaDoseKind.manual => false,
  };

  bool get needsWeight =>
      kind == PautaDoseKind.proportional || kind == PautaDoseKind.bands;
  bool get needsVolume => kind == PautaDoseKind.waterFeed;
  bool get needsAnimals =>
      kind == PautaDoseKind.fixed || kind == PautaDoseKind.vaccination;
  bool get needsConcentration =>
      kind == PautaDoseKind.proportional &&
      (ratio?.unit.toLowerCase() == 'mg' || ratio?.unit.toLowerCase() == 'g');

  PautaDoseResult calculate({
    Quantity? weightKg,
    Quantity? volume,
    Quantity? animals,
    Quantity? concentration,
    int fixedIndex = 0,
  }) {
    switch (kind) {
      case PautaDoseKind.proportional:
        final r = ratio;
        if (r == null || weightKg == null || !weightKg.positive) {
          throw const FormatException('Indica un peso mayor que cero.');
        }
        final low = weightKg * r.low / r.perKg;
        final high = weightKg * r.high / r.perKg;
        final value = _rangeText(low, high, r.unit);
        final detail =
            '${weightKg.display()} kg × ${r.low.display()}'
            '${r.isRange ? ' a ${r.high.display()}' : ''} ${r.unit}'
            ' ÷ ${r.perKg.display()} kg';
        final extra = _concentrationText(low, high, r.unit, concentration);
        return PautaDoseResult(
          title: 'Dosis proporcional al peso',
          value: value,
          detail: extra == null ? detail : '$detail\n$extra',
        );
      case PautaDoseKind.bands:
        if (weightKg == null || !weightKg.positive) {
          throw const FormatException('Indica un peso mayor que cero.');
        }
        final matching = bands
            .where((band) => band.contains(weightKg))
            .toList();
        if (matching.isEmpty) {
          throw const FormatException(
            'El peso no cae en ninguna banda documentada. Revisa la tabla y '
            'no inventes una dosis intermedia.',
          );
        }
        final band = matching.first;
        // Tables may repeat the same row in their literal and structured text.
        // Equivalent quantities are safe to display; conflicting rows are not
        // resolved by their order, including shared inclusive boundaries.
        if (matching
            .skip(1)
            .any((other) => !_sameAmount(band.amount, other.amount))) {
          throw const FormatException(
            'El peso coincide con bandas que declaran dosis diferentes. '
            'Revisa la tabla y la categoría; no se elige una dosis automáticamente.',
          );
        }
        return PautaDoseResult(
          title: 'Banda de peso',
          value: band.amount.display,
          detail: '${weightKg.display()} kg · ${band.label}',
        );
      case PautaDoseKind.waterFeed:
        final amount = waterFeedAmount;
        final label = volumeLabel;
        if (amount == null || label == null || volume == null) {
          throw const FormatException('Indica el volumen o la cantidad.');
        }
        if (!volume.positive) {
          throw const FormatException('El volumen debe ser mayor que cero.');
        }
        final per = waterFeedPer ?? Quantity.parse('1');
        final low = amount.low == null ? null : amount.low! * volume / per;
        final high = amount.high == null ? null : amount.high! * volume / per;
        if (low == null) {
          throw const FormatException(
            'La ficha no declara una cantidad numérica para agua/alimento.',
          );
        }
        return PautaDoseResult(
          title: 'Cantidad para el agua o alimento',
          value: _rangeText(low, high, amount.unit),
          detail:
              '${amount.display} por ${per.display()} $label × '
              '${volume.display()} $label',
        );
      case PautaDoseKind.fixed:
      case PautaDoseKind.vaccination:
        if (fixedOptions.isEmpty) {
          throw const FormatException(
            'La ficha no declara una cantidad fija numérica.',
          );
        }
        final amount =
            fixedOptions[fixedIndex.clamp(0, fixedOptions.length - 1)];
        final count = animals ?? Quantity.parse('1');
        if (!count.positive || count.n % count.d != BigInt.zero) {
          throw const FormatException(
            'El número de individuos debe ser un entero mayor que cero.',
          );
        }
        final low = amount.low == null ? null : amount.low! * count;
        final high = amount.high == null ? null : amount.high! * count;
        if (low == null) {
          throw const FormatException(
            'La ficha no declara una cantidad numérica.',
          );
        }
        final value = _rangeText(low, high, amount.unit);
        final tablets =
            amount.unit.toLowerCase().startsWith('tableta') &&
                !amount.isRange &&
                low.d == BigInt.one
            ? TabletBreakdown.from(low, allowedParts: 1).descriptiveQuantity
            : null;
        return PautaDoseResult(
          title: kind == PautaDoseKind.vaccination
              ? 'Dosis del esquema vacunal'
              : 'Dosis fija por individuo',
          value: tablets ?? value,
          detail:
              '${amount.display} por individuo × ${count.display()} individuo(s). '
              'El peso no interviene.',
        );
      case PautaDoseKind.manual:
        throw const FormatException(
          'Esta pauta no declara una regla aritmética. Usa el texto literal y '
          'transcríbela en la calculadora de empaque.',
        );
    }
  }

  static bool _sameAmount(PautaDoseAmount first, PautaDoseAmount second) {
    if (first.unit.trim().toLowerCase() != second.unit.trim().toLowerCase() ||
        first.low == null ||
        second.low == null) {
      return false;
    }
    return first.low!.compareTo(second.low!) == 0 &&
        (first.high ?? first.low!).compareTo(second.high ?? second.low!) == 0;
  }

  static PautaDosePlan from(ManufacturerPauta pauta, {String? canal}) {
    final visible = canal == null
        ? mostrarPautasSinRevisar()
        : mostrarPautasSinRevisar(canal);
    if (!visible) {
      return PautaDosePlan(
        pauta: pauta,
        kind: PautaDoseKind.manual,
        note:
            'Este canal no muestra pautas sin revisión clínica. Conserva el '
            'texto literal y no calcules una dosis automática.',
      );
    }
    if (!pauta.trustworthy) {
      return PautaDosePlan(
        pauta: pauta,
        kind: PautaDoseKind.manual,
        note:
            'La ficha tiene avisos de integridad. No se calcula hasta revisar '
            'esos avisos; conserva el texto literal y la bibliografía.',
      );
    }
    if (pauta.ambiguousSachetUnit) {
      return PautaDosePlan(
        pauta: pauta,
        kind: PautaDoseKind.manual,
        note:
            'La ficha expresa gramos de contenido y sobres. Revisa las proporciones de la etiqueta antes de calcular.',
      );
    }
    if (pauta.hasAlternativeDoseBases) {
      return PautaDosePlan(
        pauta: pauta,
        kind: PautaDoseKind.manual,
        note:
            'La ficha declara más de una modalidad de dosificación. No se elige '
            'una automáticamente; revisa la modalidad y transcribe su cantidad.',
      );
    }
    if (_hasMultipleWeightReferences(pauta.doseReference)) {
      return PautaDosePlan(
        pauta: pauta,
        kind: PautaDoseKind.manual,
        note:
            'La ficha declara varias referencias de peso (por especie o '
            'categoría). No se elige una automáticamente; revisa la especie y '
            'transcribe la cantidad que le corresponde.',
      );
    }
    final ratio =
        pauta.rule == PautaRule.weightBands &&
            RegExp(
              r'banda|según peso|tabla',
              caseSensitive: false,
            ).hasMatch(pauta.doseReference)
        ? null
        : _ratioFor(pauta);
    if (ratio != null) {
      return PautaDosePlan(
        pauta: pauta,
        kind: PautaDoseKind.proportional,
        ratio: ratio,
        note:
            'La ficha declara una cantidad por kg. La calculadora multiplica '
            'esa cantidad por el peso, sin cambiar la unidad ni la referencia.',
      );
    }

    final fixed = _fixedFor(pauta);
    final bands = switch (pauta.rule) {
      PautaRule.weightBands ||
      PautaRule.other ||
      PautaRule.unspecified => _bandsFor(pauta),
      _ => const <PautaDoseBand>[],
    };
    if (pauta.rule == PautaRule.weightBands && bands.isNotEmpty) {
      return PautaDosePlan(
        pauta: pauta,
        kind: PautaDoseKind.bands,
        bands: bands,
        note:
            'La ficha trae una tabla por bandas. Elige el peso y la calculadora '
            'selecciona la banda documentada; no interpola ni redondea.',
      );
    }
    if (fixed.isNotEmpty &&
        (_referencePerAnimal(pauta) ||
            pauta.rule == PautaRule.fixedPerAnimal ||
            pauta.rule == PautaRule.vaccination)) {
      return PautaDosePlan(
        pauta: pauta,
        kind: pauta.rule == PautaRule.vaccination
            ? PautaDoseKind.vaccination
            : PautaDoseKind.fixed,
        fixedOptions: fixed,
        note:
            'La ficha declara una cantidad fija por individuo. El peso no '
            'interviene; el número de individuos solo multiplica la cantidad.',
      );
    }
    if (bands.isNotEmpty) {
      return PautaDosePlan(
        pauta: pauta,
        kind: PautaDoseKind.bands,
        bands: bands,
        note:
            'La ficha trae una tabla por bandas. Elige el peso y la calculadora '
            'selecciona la banda documentada; no interpola ni redondea.',
      );
    }

    if (pauta.rule == PautaRule.waterFeed) {
      final water = _waterFeedFor(pauta);
      if (water != null) {
        return PautaDosePlan(
          pauta: pauta,
          kind: PautaDoseKind.waterFeed,
          waterFeedAmount: water.amount,
          waterFeedPer: water.per,
          volumeLabel: water.label,
          note:
              'La ficha declara una concentración en agua o alimento. Indica '
              'los litros o kilos que vas a preparar.',
        );
      }
    }

    return PautaDosePlan(
      pauta: pauta,
      kind: PautaDoseKind.manual,
      note:
          'La ficha no declara una cantidad numérica o una regla que se pueda '
          'aplicar sin inventar datos. Conserva el texto literal.',
    );
  }

  /// «por 10 kg (perros) / por 2 kg (gatos)» y «por 20 kg (o 10 kg si
  /// necesario)» son referencias distintas; elegir una cambiaría la dosis de
  /// la especie o de la situación que se está revisando. La equivalencia entre
  /// paréntesis («por 10 kg (equivalente a 20 mg/kg)») no cuenta como segunda
  /// referencia porque la unidad de masa por kg no es un denominador de peso.
  static bool _hasMultipleWeightReferences(String reference) {
    final references = RegExp(
      r'(?:por|cada)\s*(?:\d+(?:[.,]\d+)?\s*)?kg\b'
      r'|/\s*\d+(?:[.,]\d+)?\s*kg\b'
      r'|\bo\s+\d+(?:[.,]\d+)?\s*kg\b',
      caseSensitive: false,
    ).allMatches(reference.toLowerCase()).length;
    return references > 1;
  }

  static PautaDoseRatio? _ratioFor(ManufacturerPauta pauta) {
    if (pauta.calculator == null) return null;
    final reference = pauta.doseReference.toLowerCase();
    if (reference.contains('litro') ||
        reference.contains('alimento') ||
        RegExp(r'\bagua\b').hasMatch(reference)) {
      return null;
    }
    if (_hasMultipleWeightReferences(pauta.doseReference)) return null;
    final amount = _amount(pauta.doseAmount, pauta.doseUnit);
    if (amount == null || amount.low == null) return null;
    final exact = pauta.weightReference;
    if (exact != null) {
      return PautaDoseRatio(
        low: amount.low!,
        high: amount.high ?? amount.low!,
        perKg: Quantity.parse(exact.kg),
        unit: _unit(exact.unit),
        text: exact.text,
      );
    }
    final perKg =
        RegExp(
          r'(?:por|cada)\s*(?:(\d+(?:[.,]\d+)?)\s*)?kg\b',
        ).firstMatch(reference) ??
        RegExp(r'/\s*(\d+(?:[.,]\d+)?)\s*kg\b').firstMatch(reference);
    if (perKg == null) return null;
    final kg = perKg.group(1);
    return PautaDoseRatio(
      low: amount.low!,
      high: amount.high ?? amount.low!,
      perKg: Quantity.parse((kg ?? '1').replaceAll(',', '.')),
      unit: _unit(pauta.doseUnit),
      text: pauta.doseReference,
    );
  }

  static List<PautaDoseBand> _bandsFor(ManufacturerPauta pauta) {
    final sources = <String>[];
    if (pauta.weightBands.toLowerCase().contains('kg')) {
      sources.add(pauta.weightBands);
    }
    if (pauta.rule == PautaRule.weightBands &&
        pauta.literal.toLowerCase().contains('kg')) {
      sources.add(pauta.literal);
    }
    final bands = <PautaDoseBand>[];
    for (final source in sources) {
      final segments = source
          .split(RegExp(r'[;\n]|\.\s+'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty);
      for (final segment in segments) {
        final range = _weightRange(segment);
        if (range == null) continue;
        final parsed = _amountIn(segment);
        if (parsed == null) continue;
        final band = PautaDoseBand(
          label: segment,
          amount: parsed,
          min: range.min,
          max: range.max,
          minExclusive: range.minExclusive,
          maxExclusive: range.maxExclusive,
        );
        if (!bands.any((b) => b.label == band.label)) bands.add(band);
      }
    }
    return bands;
  }

  static ({PautaDoseAmount amount, String label, Quantity per})? _waterFeedFor(
    ManufacturerPauta pauta,
  ) {
    final reference = pauta.doseReference.toLowerCase();
    final String label;
    if (reference.contains('litro') || reference.contains('agua')) {
      label = 'litro(s) de agua';
    } else if (reference.contains('tonelada')) {
      label = 'tonelada(s) de alimento';
    } else if (reference.contains('alimento') || reference.contains('comida')) {
      label = 'kg de alimento';
    } else {
      return null;
    }
    final amount = _amount(pauta.doseAmount, pauta.doseUnit);
    if (amount == null || amount.low == null) return null;
    final per = _waterFeedPer(reference, label);
    if (per == null || !per.positive) return null;
    return (amount: amount, label: label, per: per);
  }

  static Quantity? _waterFeedPer(String reference, String label) {
    final unit = label.contains('tonelada')
        ? 'toneladas?'
        : label.contains('litro')
        ? '(?:l|litros?)\\b'
        : '(?:kg|kilos?)\\b';
    // «por 10 o 20 kg» o «por 1 o 2 litros»: dos denominadores documentados.
    final alternatives = RegExp(
      '(\\d[\\d.,]*(?:\\s\\d{3})*)\\s*(?:o|/)\\s*'
      '(\\d[\\d.,]*(?:\\s\\d{3})*)\\s*$unit',
      caseSensitive: false,
    );
    if (alternatives.hasMatch(reference)) return null;
    // Agua y alimento (o dos preparaciones) en la misma ficha obligan a
    // decidir cuál se prepara; el plan no puede elegir por el usuario.
    final preparations = RegExp(
      r'\d[\d.,]*(?:\s\d{3})*\s*(?:l|litros?|kg|kilos?|toneladas?)\b',
      caseSensitive: false,
    ).allMatches(reference).length;
    if (preparations > 1) return null;
    final match = RegExp(
      '(\\d[\\d.,]*(?:\\s\\d{3})*)\\s*$unit',
      caseSensitive: false,
    ).firstMatch(reference);
    if (match == null) return Quantity.parse('1');
    // Un denominador impreso pero ilegible no se sustituye por 1.
    return _quantity(_normalizeDenominator(match.group(1)!));
  }

  /// Acepta "1,000", "1 000", "1.000" y "1,000,000" como enteros; "1,5" y
  /// "1.5" como decimales.
  static String _normalizeDenominator(String raw) {
    var text = raw.replaceAll(RegExp(r'\s+'), '');
    // A leading zero denotes a decimal fraction, not thousands grouping.
    // In particular, 0,125 L is 125 mL, never 125 L.
    if (RegExp(r'^0[.,]\d+$').hasMatch(text)) {
      return text.replaceAll(',', '.');
    }

    if (RegExp(r'^\d{1,3}(?:[.,]\d{3})+$').hasMatch(text)) {
      return text.replaceAll(RegExp(r'[.,]'), '');
    }
    final lastDot = text.lastIndexOf('.');
    final lastComma = text.lastIndexOf(',');
    if (lastDot >= 0 && lastComma >= 0) {
      text = lastComma > lastDot
          ? text.replaceAll('.', '').replaceAll(',', '.')
          : text.replaceAll(',', '');
    } else if (lastComma >= 0) {
      final parts = text.split(',');
      text = parts.length == 2 && parts.last.length == 3
          ? parts.join()
          : text.replaceAll(',', '.');
    } else if (lastDot >= 0) {
      final parts = text.split('.');
      if (parts.length == 2 && parts.last.length == 3) {
        text = parts.join();
      }
    }
    return text;
  }

  static bool _referencePerAnimal(ManufacturerPauta pauta) {
    final ref = pauta.doseReference.toLowerCase();
    if (RegExp(r'\b(?:litros?|agua|alimento|toneladas?)\b').hasMatch(ref)) {
      return false;
    }
    return RegExp(
      r'\b(?:por|x)\s+(?:cada\s+)?(?:animal(?:es)?|individuos?|cabeza)\b',
      caseSensitive: false,
    ).hasMatch(ref);
  }

  static List<PautaDoseAmount> _fixedFor(ManufacturerPauta pauta) {
    final raw = pauta.doseAmount.trim();
    if (raw.isEmpty) return const [];
    // «5 (o 2.5 para anestro)» o «3 sobres día 1 luego 1; mitad para menores»
    // ligan cada cantidad a una condición. El plan no tiene forma de mostrar
    // esa condición, así que no elige una sin contexto.
    if (_hasConditionalDoseAlternatives(raw)) return const [];
    final parts = raw
        .split(RegExp(r'\s+o\s+|\s+/\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.length > 1 &&
        parts.every((p) => _amount(p, pauta.doseUnit) != null)) {
      return [for (final part in parts) ?_amount(part, pauta.doseUnit)];
    }
    final amount = _amount(raw, pauta.doseUnit);
    return amount == null ? const [] : [amount];
  }

  static bool _hasConditionalDoseAlternatives(String raw) {
    final numbers = RegExp(r'\d+(?:[.,]\d+)?').allMatches(raw).length;
    if (numbers < 2) return false;
    if (raw.contains('(') || raw.contains(')')) return true;
    return RegExp(
      r'\b(?:para|en caso de|si|cuando)\b',
      caseSensitive: false,
    ).hasMatch(raw);
  }

  /// Unidad completa: el límite de palabra final no basta para «mcg» (la «g»
  /// final se leería como gramos), así que se exige que no venga precedida de
  /// otra letra y se reconocen las alternativas largas primero.
  static final RegExp _unitPattern = RegExp(
    r'(?<![a-záéíóúü])(mcg|µg|μg|mg|kg|ml|mililitros?|cc|g|tabletas?|tabs?|'
    r'comprimidos?|c[aá]psulas?|sobres?|gotas?|pipetas?|aplicadores?|'
    r'aplicaci[oó]n(?:es)?|unidades?|ui|l|litros?)\b',
    caseSensitive: false,
  );

  static final List<RegExp> _weightConditionPatterns = [
    RegExp(
      r'\d+(?:[.,]\d+)?\s*(?:-|–|a)\s*(?:<|≤)?\s*\d+(?:[.,]\d+)?\s*kg\b',
      caseSensitive: false,
    ),
    RegExp(
      r'(?:menos de|menor(?:es)? a|hasta|≤|<|más de|mayor(?:es)? a|≥|>|\+)\s*'
      r'\d+(?:[.,]\d+)?\s*kg\b',
      caseSensitive: false,
    ),
    RegExp(
      r'\d+(?:[.,]\d+)?\s*kg\s*(?:o|y)\s*(?:menos|más)\b',
      caseSensitive: false,
    ),
  ];

  /// Quita la condición de peso antes de buscar la cantidad: «Menos de 10 kg
  /// administrar 5 mL» no convierte 10 kg en la dosis.
  static String _withoutWeightCondition(String text) {
    var result = text;
    for (final pattern in _weightConditionPatterns) {
      result = result.replaceAll(pattern, ' ');
    }
    return result;
  }

  static PautaDoseAmount? _amountIn(String text) {
    final colon = text.lastIndexOf(':');
    final tail = colon >= 0 ? text.substring(colon + 1).trim() : text;
    final withoutWeight = _withoutWeightCondition(tail);
    final unit = _unitPattern.firstMatch(withoutWeight);
    if (unit == null) return null;
    final before = withoutWeight.substring(0, unit.start).trim();
    final amount = _lastAmount(before);
    if (amount == null) return null;
    return _amount('$amount ${unit.group(1)}', unit.group(1)!);
  }

  static PautaDoseAmount? _amount(String raw, String fallbackUnit) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    // Varias alternativas (por indicación, especie o condición) no se pueden
    // reducir a una sola cantidad sin perder información.
    if (RegExp(r'\s+/\s+|\s+o\s+', caseSensitive: false).hasMatch(text)) {
      return null;
    }
    if (RegExp(r'\d\s*/\s*\d').allMatches(text).length > 1) return null;
    final unit = _unitPattern.firstMatch(text)?.group(1);
    final unitText = _unit(unit ?? fallbackUnit);
    final numberText = _numberText(text);
    if (numberText == null) return null;
    final parts = numberText.split(RegExp(r'\s*(?:a|-|–)\s*'));
    final low = _quantity(parts.first);
    final high = parts.length > 1 ? _quantity(parts.last) : null;
    return PautaDoseAmount(
      text: numberText,
      unit: unitText,
      low: low,
      high: high,
    );
  }

  static String? _numberText(String text) {
    final normalized = text
        .replaceAll('½', '1/2')
        .replaceAll('¼', '1/4')
        .replaceAll('¾', '3/4');
    if (RegExp(r'\d\s*/\s*\d').allMatches(normalized).length > 1) return null;
    final match = RegExp(
      r'(\d+(?:[.,]\d+)?(?:\s*/\s*\d+)?)'
      r'(?:\s*(?:a|-|–)\s*(\d+(?:[.,]\d+)?(?:\s*/\s*\d+)?))?',
    ).firstMatch(normalized);
    if (match == null) return null;
    return match.group(2) == null
        ? match.group(1)!
        : '${match.group(1)} a ${match.group(2)}';
  }

  static String? _lastAmount(String text) {
    if (RegExp(r'\d\s*/\s*\d').allMatches(text).length > 1) return null;
    final matches = RegExp(
      r'(\d+(?:[.,]\d+)?(?:\s*/\s*\d+)?)'
      r'(?:\s*(?:a|-|–)\s*(\d+(?:[.,]\d+)?(?:\s*/\s*\d+)?))?',
    ).allMatches(text).toList();
    if (matches.isEmpty) return null;
    final match = matches.last;
    return match.group(2) == null
        ? match.group(1)!
        : '${match.group(1)} a ${match.group(2)}';
  }

  static Quantity? _quantity(String raw) {
    final text = raw.replaceAll(',', '.').trim();
    if (RegExp(r'^\d+\s*/\s*\d+$').hasMatch(text)) {
      final parts = text.split('/');
      final denominator = BigInt.parse(parts[1].trim());
      if (denominator == BigInt.zero) return null;
      return Quantity(BigInt.parse(parts[0].trim()), denominator);
    }
    try {
      return Quantity.parse(text);
    } on FormatException {
      return null;
    }
  }

  static String _unit(String raw) {
    final value = raw.trim().toLowerCase();
    return switch (value) {
      'ml' || 'mililitro' || 'mililitros' || 'cc' || 'ml/kg' => 'mL',
      'l' || 'litro' || 'litros' => 'L',
      'mg/kg' => 'mg',
      'g/kg' => 'g',
      'mcg' || 'µg' || 'μg' || 'mcg/kg' || 'µg/kg' || 'μg/kg' => 'µg',
      'tab' || 'tabs' || 'tableta' || 'tabletas' => 'tableta(s)',
      'comprimido' || 'comprimidos' => 'comprimido(s)',
      'cápsula' || 'cápsulas' || 'capsula' || 'capsulas' => 'cápsula(s)',
      'sobre' || 'sobres' => 'sobre(s)',
      'gota' || 'gotas' => 'gota(s)',
      'pipeta' || 'pipetas' => 'pipeta(s)',
      'aplicador' || 'aplicadores' => 'aplicador(es)',
      'unidad' || 'unidades' => 'unidad(es)',
      'ui' => 'UI',
      _ => raw.trim(),
    };
  }

  static ({Quantity? min, Quantity? max, bool minExclusive, bool maxExclusive})?
  _weightRange(String text) {
    final compound = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*(?:-|–|a)\s*(<|≤)\s*(\d+(?:[.,]\d+)?)\s*kg\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (compound != null) {
      return (
        min: _quantity(compound.group(1)!),
        max: _quantity(compound.group(3)!),
        minExclusive: false,
        maxExclusive: compound.group(2) == '<',
      );
    }
    final between = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*(?:-|–|a)\s*(\d+(?:[.,]\d+)?)\s*kg\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (between != null) {
      return (
        min: _quantity(between.group(1)!),
        max: _quantity(between.group(2)!),
        minExclusive: false,
        maxExclusive: false,
      );
    }
    final less = RegExp(
      r'(menos de|menor(?:es)? a|hasta|≤|<)\s*(\d+(?:[.,]\d+)?)\s*kg\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (less != null) {
      final comparator = less.group(1)!.toLowerCase();
      return (
        min: null,
        max: _quantity(less.group(2)!),
        minExclusive: false,
        maxExclusive:
            comparator == 'menos de' ||
            comparator == '<' ||
            comparator.startsWith('menor'),
      );
    }
    final more = RegExp(
      r'(más de|mayor(?:es)? a|≥|>|\+)\s*(\d+(?:[.,]\d+)?)\s*kg\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (more != null) {
      final comparator = more.group(1)!.toLowerCase();
      return (
        min: _quantity(more.group(2)!),
        max: null,
        minExclusive:
            comparator == 'más de' ||
            comparator == '>' ||
            comparator.startsWith('mayor'),
        maxExclusive: false,
      );
    }
    final lessTail = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*kg\s*(?:o|y)\s*menos\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (lessTail != null) {
      return (
        min: null,
        max: _quantity(lessTail.group(1)!),
        minExclusive: false,
        maxExclusive: false,
      );
    }
    final moreTail = RegExp(
      r'(\d+(?:[.,]\d+)?)\s*kg\s*(?:o|y)\s*más\b',
      caseSensitive: false,
    ).firstMatch(text);
    if (moreTail != null) {
      return (
        min: _quantity(moreTail.group(1)!),
        max: null,
        minExclusive: false,
        maxExclusive: false,
      );
    }
    return null;
  }

  static String _rangeText(Quantity low, Quantity? high, String unit) {
    if (high == null || high.compareTo(low) == 0) {
      return '${low.display(places: 9)} $unit';
    }
    return '${low.display(places: 9)} a ${high.display(places: 9)} $unit';
  }

  static String? _concentrationText(
    Quantity low,
    Quantity high,
    String unit,
    Quantity? concentration,
  ) {
    if (concentration == null || !concentration.positive) return null;
    final normalized = unit.toLowerCase();
    if (normalized != 'mg' && normalized != 'g') return null;
    final factor = normalized == 'g'
        ? Quantity.parse('1000')
        : Quantity.parse('1');
    final lowMl = low * factor / concentration;
    final highMl = high * factor / concentration;
    return 'Volumen con ${concentration.display(places: 9)} mg/mL: '
        '${_rangeText(lowMl, highMl, 'mL')}';
  }
}

/// La beta de profesores permite revisar todos los esquemas aritméticos
/// documentados. No cambia permisos clínicos ni el estado de la fuente.
bool puedeAbrirPautaParaRevision(
  ManufacturerPauta pauta, {
  required bool canCalculate,
  String canal = const String.fromEnvironment('APP_CHANNEL'),
}) {
  if (!canCalculate || !mostrarPautasSinRevisar(canal)) return false;
  if (canal == 'beta') {
    return PautaDosePlan.from(pauta, canal: canal).canCalculate;
  }
  return pauta.canCalculate && pauta.calculator == PautaCalculator.package;
}
