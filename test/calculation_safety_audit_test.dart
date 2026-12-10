import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_dose_plan.dart';
import 'package:vetdosis_pro/modules/doses/domain/quantity.dart';

ManufacturerPauta synthetic({
  String rule = 'bandas de peso',
  String bands = '',
  String amount = '1',
  String unit = 'mL',
  String reference = '',
}) => ManufacturerPauta.read({
  'id': 'audit-synthetic',
  'product_name': 'Ejemplo aritmético sin uso clínico',
  'presentation': 'Presentación sintética',
  'dose_amount': amount,
  'dose_unit': unit,
  'dose_reference': reference,
  'rule': rule,
  'weight_bands': bands,
});

void main() {
  test(
    'conflicting inclusive boundary must not silently choose the first band',
    () {
      final plan = PautaDosePlan.from(
        synthetic(bands: '2-10 kg: 1 ml; 10-20 kg: 2 ml'),
        canal: 'beta',
      );
      expect(
        () => plan.calculate(weightKg: Quantity.parse('10')),
        throwsFormatException,
      );
      expect(plan.calculate(weightKg: Quantity.parse('8')).value, '1 mL');
      expect(plan.calculate(weightKg: Quantity.parse('15')).value, '2 mL');
    },
  );
  test('overlapping bands with different amounts require source review', () {
    final plan = PautaDosePlan.from(
      synthetic(bands: '1-20 kg: 1 ml; 10-30 kg: 2 ml'),
      canal: 'beta',
    );
    expect(
      () => plan.calculate(weightKg: Quantity.parse('15')),
      throwsFormatException,
    );
  });
  test('equivalent repeated bands do not create a conflicting amount', () {
    final plan = PautaDosePlan.from(
      synthetic(bands: '2-10 kg: 1 ml; 2 a 10 kg: 1 mL'),
      canal: 'beta',
    );
    expect(plan.calculate(weightKg: Quantity.parse('8')).value, '1 mL');
  });
  for (final denominator in ['0.125', '0,125']) {
    test('sub-litre denominator $denominator is decimal, never 125 litres', () {
      final plan = PautaDosePlan.from(
        synthetic(
          rule: 'agua/alimento',
          amount: '1',
          unit: 'g',
          reference: 'por $denominator litros de agua',
        ),
        canal: 'beta',
      );
      expect(plan.kind, PautaDoseKind.waterFeed);
      expect(plan.waterFeedPer!.compareTo(Quantity.parse('0.125')), 0);
      expect(plan.calculate(volume: Quantity.parse('1')).value, '8 g');
    });
  }
  test(
    'explicit zero denominator does not become a calculable concentration',
    () {
      final plan = PautaDosePlan.from(
        synthetic(
          rule: 'agua/alimento',
          amount: '1',
          unit: 'g',
          reference: 'por 0,000 litros de agua',
        ),
        canal: 'beta',
      );
      expect(plan.canCalculate, false);
    },
  );
  test('per-cat quantity remains per individual and ignores body weight', () {
    final plan = PautaDosePlan.from(
      synthetic(
        rule: 'fija por animal',
        amount: '2',
        unit: 'mL',
        reference: 'por gato',
      ),
      canal: 'beta',
    );
    expect(plan.needsWeight, false);
    expect(
      plan
          .calculate(
            animals: Quantity.parse('3'),
            weightKg: Quantity.parse('20'),
          )
          .value,
      '6 mL',
    );
  });
  test('body-weight PC reference retains its declared denominator', () {
    final plan = PautaDosePlan.from(
      synthetic(
        rule: 'proporcional al peso',
        amount: '2',
        unit: 'mL',
        reference: 'por 100 kg de PC',
      ),
      canal: 'beta',
    );
    expect(plan.calculate(weightKg: Quantity.parse('1000')).value, '20 mL');
  });
  test('integration channel does not enable an unreviewed arithmetic plan', () {
    final plan = PautaDosePlan.from(
      synthetic(
        rule: 'proporcional al peso',
        amount: '2',
        unit: 'mL',
        reference: 'por kg',
      ),
      canal: 'integration',
    );
    expect(plan.canCalculate, false);
  });
}
