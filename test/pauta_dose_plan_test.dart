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
    'las bandas incluyen los límites cuando la ficha dice o más/o menos',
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
      expect(plan.calculate(weightKg: Quantity.parse('10')).value, '5 g');
      expect(plan.calculate(weightKg: Quantity.parse('20')).value, '10 g');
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

  test('beta de profesores abre esquemas documentados sin validación clínica', () {
    final fija = _pauta(
      doseAmount: '1',
      doseUnit: 'mL',
      doseReference: 'por animal',
      rule: 'fija por animal',
    );
    expect(puedeAbrirPautaParaRevision(fija, canCalculate: true, canal: 'beta'), isTrue);
    expect(puedeAbrirPautaParaRevision(fija, canCalculate: true, canal: 'integration'), isFalse);
    expect(puedeAbrirPautaParaRevision(fija, canCalculate: true, canal: 'integracion'), isFalse);
    expect(puedeAbrirPautaParaRevision(fija, canCalculate: false, canal: 'beta'), isFalse);
  });

  test('beta no inventa cantidades de una pauta con errores de integridad', () {
    final dudosa = _pauta(
      doseAmount: '1',
      doseUnit: 'mL',
      doseReference: 'por animal',
      rule: 'fija por animal',
      warnings: ['referencia ambigua'],
    );
    expect(puedeAbrirPautaParaRevision(dudosa, canCalculate: true, canal: 'beta'), isFalse);
  });

  // Hallazgos CodeRabbit #213 sobre pauta_dose_plan.dart. Cada prueba usa el
  // caso literal del informe y falla con la implementación anterior.

  test('F1: varias dosis por especie no se reducen a una referencia', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'tableta',
        doseReference:
            'Perros: 1 tableta por 10 kg de peso vivo; '
            'gatos: 1 tableta por 5 kg de peso vivo',
        rule: 'proporcional al peso',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
  });

  test('F2: una dosis condicionada no se ofrece como opción única', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '5 (o 2.5 para anestro)',
        doseUnit: 'mL',
        doseReference: 'por animal',
        rule: 'fija por animal',
      ),
    );
    expect(plan.fixedOptions, isEmpty);
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
  });

  test('F3: mcg no se convierte en gramos por el sufijo g', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '500 mcg',
        doseUnit: 'mcg',
        doseReference: 'por animal',
        rule: 'fija por animal',
      ),
    );
    expect(plan.fixedOptions.single.unit, 'µg');
    expect(plan.calculate().value, '500 µg');
  });

  test('F4: una lista 5 / 7.5 / 10 no se lee como la fracción 5/7', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '5 / 7.5 / 10',
        doseUnit: 'mL',
        doseReference: 'por 10 kg de peso',
        rule: 'proporcional al peso',
      ),
    );
    expect(plan.kind, PautaDoseKind.manual);
    expect(plan.canCalculate, isFalse);
  });

  test('F5: denominador con miles repetidos y denominador ilegible', () {
    final millones = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'mL',
        doseReference: 'por 1.000.000 L de agua',
        rule: 'agua/alimento',
      ),
    );
    expect(millones.waterFeedPer?.display(), '1000000');
    expect(millones.calculate(volume: Quantity.parse('1000000')).value, '1 mL');

    final ilegible = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'mL',
        doseReference: 'por 1.2.3 L de agua',
        rule: 'agua/alimento',
      ),
    );
    expect(ilegible.kind, PautaDoseKind.manual);
    expect(ilegible.canCalculate, isFalse);
  });

  test('F6: denominador alternativo queda manual y el único se acepta', () {
    final alternativo = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'g',
        doseReference: 'por 10 o 20 kg de alimento',
        rule: 'agua/alimento',
      ),
    );
    expect(alternativo.kind, PautaDoseKind.manual);
    expect(alternativo.canCalculate, isFalse);

    final unico = PautaDosePlan.from(
      _pauta(
        doseAmount: '1',
        doseUnit: 'g',
        doseReference: 'por 20 kg de alimento',
        rule: 'agua/alimento',
      ),
    );
    expect(unico.waterFeedPer?.display(), '20');
    expect(unico.calculate(volume: Quantity.parse('40')).value, '2 g');
  });

  test('F7: la condición de peso no se toma como dosis', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '5 / 10 / 15',
        doseUnit: 'mL',
        rule: 'bandas de peso',
        weightBands:
            'Menos de 10 kg administrar 5 mL; '
            '10 a 20 kg administrar 10 mL; '
            'Más de 20 kg administrar 15 mL',
      ),
    );
    expect(plan.calculate(weightKg: Quantity.parse('5')).value, '5 mL');
    expect(plan.calculate(weightKg: Quantity.parse('15')).value, '10 mL');
    expect(plan.calculate(weightKg: Quantity.parse('25')).value, '15 mL');
  });

  test('F8: el rango compuesto 4 a <7.5 kg conserva el mínimo', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '5 / 10',
        doseUnit: 'mL',
        rule: 'bandas de peso',
        weightBands: '4 a <7.5 kg: 5 mL; 7.5 a 10 kg: 10 mL',
      ),
    );
    expect(plan.calculate(weightKg: Quantity.parse('4')).value, '5 mL');
    expect(
      () => plan.calculate(weightKg: Quantity.parse('3')),
      throwsFormatException,
    );
    expect(plan.calculate(weightKg: Quantity.parse('7.5')).value, '10 mL');
  });

  test('F9: la fracción 1/2 se calcula como 0,5 mL por individuo', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '1/2',
        doseUnit: 'mL',
        doseReference: 'por animal',
        rule: 'fija por animal',
      ),
    );
    expect(plan.fixedOptions.single.display, '1/2 mL');
    expect(plan.calculate().value, '0,5 mL');
  });

  test('F10: un rango de peso suelto no se interpreta como dosis', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '5',
        doseUnit: 'mL',
        rule: 'bandas de peso',
        weightBands: '30-150 kg; 10 a 20 kg: 5 mL',
      ),
    );
    expect(plan.bands.length, 1);
    expect(plan.bands.single.amount.unit, 'mL');
    expect(
      () => plan.calculate(weightKg: Quantity.parse('100')),
      throwsFormatException,
    );

    final conservado = PautaDosePlan.from(
      _pauta(
        doseAmount: '10',
        doseUnit: 'g',
        rule: 'bandas de peso',
        weightBands: '30-150 kg: 10 g',
      ),
    );
    expect(conservado.calculate(weightKg: Quantity.parse('100')).value, '10 g');
  });

  test('F11: el número de individuos se valida por valor, no por fracción', () {
    final plan = PautaDosePlan.from(
      _pauta(
        doseAmount: '10',
        doseUnit: 'mL',
        doseReference: 'por animal',
        rule: 'fija por animal',
      ),
    );
    expect(
      plan.calculate(animals: Quantity(BigInt.from(4), BigInt.from(2))).value,
      '20 mL',
    );
    expect(
      () => plan.calculate(animals: Quantity(BigInt.from(7), BigInt.from(2))),
      throwsFormatException,
    );
  });

  test('F12: hasta y ≤ incluyen el límite superior; menos de y < no', () {
    final hasta = PautaDosePlan.from(
      _pauta(
        doseAmount: '5 / 10',
        doseUnit: 'g',
        rule: 'bandas de peso',
        weightBands: 'hasta 10 kg: 5 g; más de 10 kg: 10 g',
      ),
    );
    expect(hasta.calculate(weightKg: Quantity.parse('10')).value, '5 g');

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
