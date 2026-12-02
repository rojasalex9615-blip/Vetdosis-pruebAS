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
    expect(plan.waterFeedPer?.display(), '1000');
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
}
