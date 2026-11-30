import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/anesthesia/domain/anesthesia_record.dart';

void main() {
  test('roundtrip preserves fields and chronological observations', () {
    final fields = {'Especie': 'Canino'};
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
    expect(restored.readings.first.$2['SpO₂ (%)'], '98');
    expect(restored.readings.last.$1.difference(restored.readings.first.$1),
      const Duration(minutes: 5));
  });
  test('rejects unknown schema version', () {
    expect(() => AnesthesiaRecord.fromJson({'schema_version': 2}),
      throwsFormatException);
  });
}
