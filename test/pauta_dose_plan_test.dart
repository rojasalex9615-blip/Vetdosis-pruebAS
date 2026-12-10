import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_dose_plan.dart';
import 'package:vetdosis_pro/modules/doses/domain/quantity.dart';

ManufacturerPauta _pauta({
  String doseAmount = '',
  String doseUnit = '',
  String doseReference = '',
  String rule = 'proporcional al peso',
  String weightBands = 'no aplica',
  String literal = '',
  List<String> warnings = const [],
}) => ManufacturerPauta.read({
  'id': 'p1',
  'product_name': 'PRODUCTO',
  'presentation': 'Frasco 100 mL',
  'dose_amount': doseAmount,
  'dose_unit': doseUnit,
  'dose_reference': doseReference,
  'rule': rule,
  'weight_bands': weightBands,
  'literal': literal,
  'warnings': warnings,
});

void main() {
  test('las bandas de peso seleccionan la fila que contiene el peso', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1 a 5',
        doseUnit: 'mL',
        rule: 'bandas de peso',
        weightBands:
            '2-10 kg: 1 ml; 10-20 kg: 2 ml; 20-50 kg: 5 ml; >50 kg: 10 ml',
        literal:
            'Porcinos: 2 a 10 kg p.v.: 1 ml. 10 a 20 kg p.v.: 2 ml. '
            '20 a 50 kg p.v.: 5 ml. Más de 50 kg p.v.: 10 ml.',
      ),
    );
    expect(plan.kind, PautaDoseKind.bands);
    expect(plan.canCalculate, isTrue);
    expect(plan.calculate(weightKg: Quantity.parse('8')).value, '1 mL');
    expect(plan.calculate(weightKg: Quantity.parse('15')).value, '2 mL');
    expect(plan.calculate(weightKg: Quantity.parse('30')).value, '5 mL');
    expect(plan.calculate(weightKg: Quantity.parse('60')).value, '10 mL');
  });

  test('las bandas con menos de y más de respetan el límite', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '5 / 10 / 15',
        doseUnit: 'g',
        rule: 'bandas de peso',
        weightBands:
            'Menos de 10 kg: 5 g; De 10 a 20 kg: 10 g; Más de 20 kg: 15 g',
      ),
    );
    expect(plan.calculate(weightKg: Quantity.parse('9')).value, '5 g');
    expect(plan.calculate(weightKg: Quantity.parse('10')).value, '10 g');
    expect(plan.calculate(weightKg: Quantity.parse('20')).value, '10 g');
    expect(plan.calculate(weightKg: Quantity.parse('21')).value, '15 g');
  });

  test('la dosis fija multiplica por individuos sin usar el peso', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '10 o 5',
        doseUnit: 'mL',
        doseReference: 'por animal',
        rule: 'fija por animal',
      ),
    );
    expect(plan.kind, PautaDoseKind.fixed);
    expect(plan.fixedOptions.map((e) => e.display), ['10 mL', '5 mL']);
    expect(plan.calculate(animals: Quantity.parse('3')).value, '30 mL');
    expect(
      plan.calculate(animals: Quantity.parse('3'), fixedIndex: 1).value,
      '15 mL',
    );
  });

  test('agua o alimento multiplica por los litros preparados', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '2 a 10',
        doseUnit: 'g',
        doseReference: 'por litro de agua de bebida',
        rule: 'agua/alimento',
      ),
    );
    expect(plan.kind, PautaDoseKind.waterFeed);
    expect(plan.volumeLabel, 'litro(s) de agua');
    expect(plan.waterFeedPer?.display(), '1');
    expect(plan.calculate(volume: Quantity.parse('100')).value, '200 a 1000 g');
  });

  test('agua o alimento respeta el denominador de la ficha', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'mL',
        doseReference: 'por 1,000 L de agua de bebida',
        rule: 'agua/alimento',
      ),
    );
    expect(plan.volumeLabel, 'litro(s) de agua');
    expect(plan.waterFeedPer?.display(), '1000');
    expect(plan.calculate(volume: Quantity.parse('1000')).value, '1 mL');
    expect(plan.calculate(volume: Quantity.parse('2000')).value, '2 mL');
  });

  test('una proporción por kg conserva la referencia de la ficha', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'mL',
        doseReference: 'por 10 kg de peso',
        literal: '1 mL por 10 kg',
      ),
    );
    expect(plan.kind, PautaDoseKind.proportional);
    expect(plan.calculate(weightKg: Quantity.parse('20')).value, '2 mL');
  });

  test('una proporción con rango conserva el rango de la ficha', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1 a 6.5',
        doseUnit: 'mL',
        doseReference: '1-6.5 mL/30 kg',
        rule: 'bandas de peso',
      ),
    );
    expect(plan.kind, PautaDoseKind.proportional);
    expect(plan.calculate(weightKg: Quantity.parse('300')).value, '10 a 65 mL');
  });

  test('la dosis en mg calcula volumen solo con concentración', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '5',
        doseUnit: 'mg',
        doseReference: 'por kg de peso vivo',
        literal: '5 mg/kg',
      ),
    );
    final result = plan.calculate(
      weightKg: Quantity.parse('10'),
      concentration: Quantity.parse('50'),
    );
    expect(result.value, '50 mg');
    expect(result.detail, contains('1 mL'));
  });

  test('una unidad sin calculadora proporcional no se fuerza a calcular', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'kg',
        doseReference: 'por 10 kg de peso',
      ),
    );
    expect(plan.canCalculate, isFalse);
    expect(plan.kind, PautaDoseKind.manual);
  });

  test('una ficha con avisos de integridad no se calcula', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'mL',
        doseReference: 'por animal',
        rule: 'fija por animal',
        warnings: ['Dosis discrepante entre prospecto y etiqueta'],
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
    expect(plan.note, contains('avisos de integridad'));
    expect(
      () => plan.calculate(animals: Quantity.parse('1')),
      throwsFormatException,
    );
  });

  test('el canal de integración no calcula pautas sin revisión clínica', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'mL',
        doseReference: 'por 10 kg de peso',
      ),
      canal: 'integracion',
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
    expect(plan.note, contains('no muestra pautas sin revisión'));
  });

  test('una ficha con varias modalidades no elige una automáticamente', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '10',
        doseUnit: 'mg',
        doseReference: '10 mg/kg de peso vivo o 1 mL por animal',
        rule: 'proporcional al peso',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
    expect(plan.note, contains('más de una modalidad'));
  });

  test('una ficha sin cantidad numérica no inventa cálculo', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: 'no especificado',
        doseUnit: 'no aplica',
        doseReference: 'sobre el área afectada',
        rule: 'otra',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
    expect(() => plan.calculate(), throwsFormatException);
  });
  test('agua respeta el denominador de mil litros y los decimales', () {
    final thousands = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'g',
        doseReference: 'por 1,000 L de agua',
        rule: 'agua/alimento',
      ),
    );
    expect(thousands.calculate(volume: Quantity.parse('2000')).value, '2 g');

    final decimal = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'mL',
        doseReference: 'por 1.5 L de agua',
        rule: 'agua/alimento',
      ),
    );
    expect(decimal.calculate(volume: Quantity.parse('3')).value, '2 mL');
  });

  test('alimento respeta toneladas y kilos de alimento', () {
    final tons = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'kg',
        doseReference: 'por 2 toneladas de alimento',
        rule: 'agua/alimento',
      ),
    );
    expect(tons.calculate(volume: Quantity.parse('6')).value, '3 kg');

    final kilos = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'g',
        doseReference: 'por 1,000 kg de alimento',
        rule: 'agua/alimento',
      ),
    );
    expect(kilos.calculate(volume: Quantity.parse('500')).value, '0,5 g');
  });

  test(
    'las bandas mantienen límites inclusivos sin resolver dosis contradictorias',
    () {
      final plan = PautaDosePlan.from(
        _pauta(
          doseAmount: '5 / 10 / 15',
          doseUnit: 'g',
          rule: 'bandas de peso',
          weightBands:
              '10 kg o menos: 5 g; 10 a 20 kg: 10 g; 20 kg o más: 15 g',
        ),
      );
      expect(plan.bands.first.contains(Quantity.parse('10')), isTrue);
      expect(plan.bands[1].contains(Quantity.parse('10')), isTrue);
      expect(
        () => plan.calculate(weightKg: Quantity.parse('10')),
        throwsFormatException,
      );
      expect(
        () => plan.calculate(weightKg: Quantity.parse('20')),
        throwsFormatException,
      );
      expect(plan.calculate(weightKg: Quantity.parse('9')).value, '5 g');
      expect(plan.calculate(weightKg: Quantity.parse('15')).value, '10 g');
      expect(plan.calculate(weightKg: Quantity.parse('21')).value, '15 g');
    },
  );

  test('la concentración en gramos se convierte a mL con mg/mL', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'g',
        doseReference: 'por 10 kg de peso',
        literal: '1 g por 10 kg',
      ),
    );
    final result = plan.calculate(
      weightKg: Quantity.parse('20'),
      concentration: Quantity.parse('500'),
    );
    expect(result.value, '2 g');
    expect(result.detail, contains('4 mL'));
  });

  test('una dosis fija en litros conserva la unidad', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'L',
        doseReference: 'por animal',
        rule: 'fija por animal',
      ),
    );
    expect(plan.calculate(animals: Quantity.parse('2')).value, '2 L');
  });

  test(
    'beta de profesores abre esquemas documentados sin validación clínica',
    () {
      final fija = _pauta(
        doseAmount: '1',
        doseUnit: 'mL',
        doseReference: 'por animal',
        rule: 'fija por animal',
      );
      expect(
        puedeAbrirPautaParaRevision(fija, canCalculate: true, canal: 'beta'),
        isTrue,
      );
      expect(
        puedeAbrirPautaParaRevision(
          fija,
          canCalculate: true,
          canal: 'integration',
        ),
        isFalse,
      );
      expect(
        puedeAbrirPautaParaRevision(
          fija,
          canCalculate: true,
          canal: 'integracion',
        ),
        isFalse,
      );
      expect(
        puedeAbrirPautaParaRevision(fija, canCalculate: false, canal: 'beta'),
        isFalse,
      );
    },
  );

  test('beta no inventa cantidades de una pauta con errores de integridad', () {
    final dudosa = _pauta(
      doseAmount: '1',
      doseUnit: 'mL',
      doseReference: 'por animal',
      rule: 'fija por animal',
      warnings: ['referencia ambigua'],
    );
    expect(
      puedeAbrirPautaParaRevision(dudosa, canCalculate: true, canal: 'beta'),
      isFalse,
    );
  });

  test('el número de individuos acepta enteros escritos como decimal', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '10',
        doseUnit: 'mL',
        doseReference: 'por animal',
        rule: 'fija por animal',
      ),
    );
    expect(plan.calculate(animals: Quantity.parse('3.0')).value, '30 mL');
    expect(
      () => plan.calculate(animals: Quantity.parse('3.5')),
      throwsFormatException,
    );
  });

  test('no elige una referencia de peso entre especies', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount:
            'variable (1/2 a 1 tableta por 10 kg en perros; '
            '1/4 a 1/2 por 2 kg en gatos)',
        doseUnit: 'tableta',
        doseReference: 'por 10 kg (perros) / por 2 kg (gatos)',
        rule: 'bandas de peso',
        weightBands:
            'Perros adultos 1/2 tab/10kg; máx 3 para >30kg. '
            'Gatos adultos 1/4 tab/2kg; máx 1 para >3kg',
        literal:
            'Perros: Perros adultos: 1/2 tableta/10 kg. Perros mayores a '
            '30 kg: no más de 3 tabletas diarias. Gatos: Adultos: 1/4 '
            'tableta/2 kg. Gatos mayores a 3 kg: no más de 1 tableta diaria.',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
  });

  test('no elige un denominador entre alternativas de alimento', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '3 a 4',
        doseUnit: 'cucharadas rasas',
        doseReference: 'por 10 o 20 kg de alimento',
        rule: 'agua/alimento',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
  });

  test('no elige un denominador entre alternativas de agua', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'g',
        doseReference: 'por 1 o 2 litros de agua',
        rule: 'agua/alimento',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
  });

  test('acepta denominadores con varios grupos de miles', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'g',
        doseReference: 'por 1,000,000 L de agua',
        rule: 'agua/alimento',
      ),
    );
    expect(plan.kind, PautaDoseKind.waterFeed);
    expect(plan.waterFeedPer?.display(), '1000000');
    expect(plan.calculate(volume: Quantity.parse('1000000')).value, '1 g');
  });

  test('un denominador impreso ilegible deja la pauta manual', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'g',
        doseReference: 'por 1.2.3 L de agua',
        rule: 'agua/alimento',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
  });

  test('una fracción fija no se parte en alternativas', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1/2',
        doseUnit: 'mL',
        doseReference: 'por animal',
        rule: 'fija por animal',
      ),
    );
    expect(plan.kind, PautaDoseKind.fixed);
    expect(plan.fixedOptions.map((e) => e.display), ['1/2 mL']);
    expect(plan.calculate(animals: Quantity.parse('1')).value, '0,5 mL');
  });

  test('una dosis condicionada entre paréntesis no se vuelve fija', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '5 (o 2.5 para anestro)',
        doseUnit: 'mL',
        doseReference: 'por animal',
        rule: 'fija por animal',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
  });

  test('una banda no usa el rango de peso como dosis', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '10',
        doseUnit: 'g',
        doseReference: 'por 30-150 kg de peso corporal',
        rule: 'bandas de peso',
        weightBands: '30-150 kg',
        literal: 'Bovinos: 10 g/30-150 kg de peso corporal cada 24 horas.',
      ),
    );
    expect(plan.kind, PautaDoseKind.bands);
    expect(plan.calculate(weightKg: Quantity.parse('100')).value, '10 g');
    expect(
      () => plan.calculate(weightKg: Quantity.parse('20')),
      throwsFormatException,
    );
  });

  test('la dosis se lee después de la condición de peso', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '5',
        doseUnit: 'mL',
        rule: 'bandas de peso',
        weightBands:
            'Menos de 10 kg administrar 5 mL; '
            '10 kg o más administrar 10 mL',
      ),
    );
    expect(plan.calculate(weightKg: Quantity.parse('9')).value, '5 mL');
    expect(plan.calculate(weightKg: Quantity.parse('10')).value, '10 mL');
  });

  test('una dosis en microgramos no se lee como gramos', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '5 mcg',
        doseUnit: 'mcg',
        doseReference: 'por animal',
        rule: 'fija por animal',
      ),
    );
    expect(plan.kind, PautaDoseKind.fixed);
    expect(plan.fixedOptions.single.unit, 'µg');
    expect(plan.calculate(animals: Quantity.parse('1')).value, '5 µg');
  });

  test('varias dosis por indicación no se reducen a una fracción', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '5 / 7.5 / 10',
        doseUnit: 'mg',
        doseReference: 'por kg de peso corporal',
        rule: 'proporcional al peso',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
  });

  test('una banda con mínimo y techo conserva ambos extremos', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'cápsula(s) según banda',
        doseReference: 'por kg / banda de peso',
        rule: 'bandas de peso',
        weightBands: '4 a <7.5 kg: 1 cápsula; 7.5 a <15 kg: 1 cápsula',
        literal: '4 a <7.5 kg: 1 cápsula 25 mg; 7.5 a <15 kg: 1 cápsula 50 mg.',
      ),
    );
    expect(
      () => plan.calculate(weightKg: Quantity.parse('3')),
      throwsFormatException,
    );
    expect(plan.calculate(weightKg: Quantity.parse('5')).value, '1 cápsula(s)');
  });

  test('hasta conserva el límite superior inclusive', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '5 / 10',
        doseUnit: 'g',
        rule: 'bandas de peso',
        weightBands: 'Hasta 10 kg: 5 g; Más de 10 kg: 10 g',
      ),
    );
    expect(plan.calculate(weightKg: Quantity.parse('10')).value, '5 g');
    expect(plan.calculate(weightKg: Quantity.parse('11')).value, '10 g');
  });

  test('una equivalencia entre paréntesis no bloquea el cálculo', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '2',
        doseUnit: 'mL',
        doseReference: 'por 10 kg (equivalente a 20 mg/kg)',
      ),
    );
    expect(plan.kind, PautaDoseKind.proportional);
    expect(plan.ratio?.perKg.display(), '10');
    expect(plan.calculate(weightKg: Quantity.parse('20')).value, '4 mL');
  });

  test('un denominador alternativo sin barra deja la pauta manual', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'mL',
        doseReference: 'por 20 kg (o 10 kg si necesario)',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
  });

  test('agua y alimento declarados juntos dejan la pauta manual', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '50',
        doseUnit: 'g',
        doseReference: 'por 500-1000 L agua o 250-500 kg alimento',
        rule: 'agua/alimento',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
  });

  test('una dosis condicionada sin paréntesis deja la pauta manual', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '3 sobres día 1 luego 1; mitad para menores',
        doseUnit: 'sobres',
        doseReference: 'por animal',
        rule: 'fija por animal',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
  });

  test('≤ incluye el límite y menos de lo excluye', () {
    final menorOIgual = PautaDosePlan.from(
      _pauta(
        doseAmount: '5 / 10',
        doseUnit: 'g',
        rule: 'bandas de peso',
        weightBands: '≤ 10 kg: 5 g; > 10 kg: 10 g',
      ),
    );
    expect(menorOIgual.calculate(weightKg: Quantity.parse('10')).value, '5 g');

    final menosDe = PautaDosePlan.from(
      _pauta(
        doseAmount: '5 / 10',
        doseUnit: 'g',
        rule: 'bandas de peso',
        weightBands: 'menos de 10 kg: 5 g; 10 a 20 kg: 10 g',
      ),
    );
    expect(menosDe.calculate(weightKg: Quantity.parse('10')).value, '10 g');
  });
}
