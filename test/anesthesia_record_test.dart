import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/anesthesia/domain/anesthesia_record.dart';

void main() {
  test('roundtrip preserves fields and chronological observations', () {
    final fields = {
      'Especie': 'Canino',
      'Clasificación ASA (criterio MVZ)': 'III; criterio documentado',
      'Fragilidad (escala y resultado registrado por MVZ)': 'Escala: X; resultado: 4',
      'Comorbilidades y función basal': 'Cardiopatía compensada',
      'Plan por etapas — preanestesia': 'Optimizar y reevaluar antes del procedimiento',
      'Plan por etapas — transanestesia': 'Monitorización continua según criterio MVZ',
      'Plan por etapas — recuperación': 'Vigilancia hasta cumplir criterios de alta',
    };
    final values = {'SpO₂ (%)': '98'};
    final record = AnesthesiaRecord(fields: fields, readings: [
      (DateTime.utc(2026, 11, 29, 12), values),
      (DateTime.utc(2026, 11, 29, 12, 5), {'SpO₂ (%)': '97'}),
    ]);
    fields['Especie'] = 'Felino';
    values['SpO₂ (%)'] = '0';
    final restored = AnesthesiaRecord.fromJson(
      Map<String, dynamic>.from(jsonDecode(jsonEncode(record.toJson())) as Map),
    );
    expect(restored.fields['Especie'], 'Canino');
    expect(restored.fields['Clasificación ASA (criterio MVZ)'],
      'III; criterio documentado');
    expect(restored.fields['Fragilidad (escala y resultado registrado por MVZ)'],
      'Escala: X; resultado: 4');
    expect(restored.fields['Comorbilidades y función basal'],
      'Cardiopatía compensada');
    expect(restored.fields['Plan por etapas — recuperación'],
      'Vigilancia hasta cumplir criterios de alta');
    expect(restored.readings.first.$2['SpO₂ (%)'], '98');
    expect(restored.readings.last.$1.difference(restored.readings.first.$1),
      const Duration(minutes: 5));
  });
  test('rejects unknown schema version', () {
    expect(() => AnesthesiaRecord.fromJson({'schema_version': 2}),
      throwsFormatException);
  });
}
