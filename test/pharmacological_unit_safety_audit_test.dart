import 'package:vetdosis_pro/modules/doses/data/supabase_dose_record_store.dart';
import 'package:vetdosis_pro/modules/doses/domain/dose_record.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/domain/dosis_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/domain/quantity.dart';

PautaFarmacologica row({
  String? unit = 'mg/kg',
  String? literal = '2–4',
  String base = 'masa',
}) => PautaFarmacologica.read({
  'id': 'synthetic-unit',
  'id_farmaco': 'synthetic-agent',
  'especie': 'Perro',
  'especies': ['Perro'],
  'dosis_min': '2',
  'dosis_max': '4',
  'base_calculo': base,
  'unidad_original': unit,
  'dosis_original': literal,
});

void main() {
  for (final unit in [
    'UI/kg',
    'mmol/kg',
    'g/kg',
    'µg/kg',
    'ng/kg',
    'mg/kg (producto total)',
  ]) {
    test(
      '$unit is not silently reinterpreted as mg or persisted by the mg/mL contract',
      () {
        final pauta = row(unit: unit);
        expect(pauta.calculable, false);
        expect(
          calcularDosisFarmacologica(pauta: pauta, peso: Quantity.parse('10')),
          isNull,
        );
        expect(pauta.dosisTexto, '2–4 $unit');
      },
    );
  }
  for (final literal in [
    '2–4 (máx. 20 mg/día)',
    '2–4 (en otra especie: 1–2)',
    '2 inicial; luego 4',
  ]) {
    test(
      'literal modality/limit remains readable without an automatic choice: $literal',
      () {
        final pauta = row(literal: literal);
        expect(pauta.calculable, false);
        expect(
          calcularDosisFarmacologica(pauta: pauta, peso: Quantity.parse('10')),
          isNull,
        );
        expect(pauta.dosisTexto, '$literal mg/kg');
      },
    );
  }
  test('explicit simple mg/kg and legacy typed mass remain supported', () {
    for (final pauta in [row(), row(unit: null, literal: null)]) {
      expect(
        calcularDosisFarmacologica(
          pauta: pauta,
          peso: Quantity.parse('10'),
        )!.texto,
        '20–40 mg',
      );
    }
  });
  test(
    'simple mL/kg remains volume; contradictory base/unit does not calculate',
    () {
      expect(
        calcularDosisFarmacologica(
          pauta: row(unit: 'mL/kg', base: 'volumen'),
          peso: Quantity.parse('10'),
        )!.texto,
        '20–40 mL',
      );
      expect(row(unit: 'mg/kg', base: 'volumen').calculable, false);
    },
  );
  test(
    'unsafe historical source remains visible as review, never a fresh mg/mL calculation',
    () {
      final source = row(unit: 'UI/kg').source;
      final saved = doseRecordFromRow({
        'id': 'historical',
        'clinic_id': 'a',
        'patient_id': 'p',
        'created_by': 'u',
        'created_by_label': 'Autor sintético',
        'created_at': '2026-12-10T10:00:00Z',
        'catalog_version': 'synthetic',
        'source_snapshot': source,
        'principio': 'Agente sintético',
        'especie': 'Perro',
        'peso_kg': '10',
        'concentracion_mg_ml': '10',
        'resultado_min': '20',
        'resultado_max': '40',
        'resultado_unidad': 'mg',
      });
      expect(saved.id, 'historical');
      expect(saved.sourceSnapshot, source);
      expect(saved.resumen, contains('pendiente de revisión'));
      expect(saved.resultadoMl, isNull);
      expect(saved.resumen, isNot(contains('20–40 mg')));
      // Imported/local frozen records get the same warning without altering data.
      final roundtrip = DoseRecord.fromJson(saved.toJson());
      expect(roundtrip.resultadoMg, saved.resultadoMg);
      expect(roundtrip.resumen, contains('pendiente de revisión'));
    },
  );
}
