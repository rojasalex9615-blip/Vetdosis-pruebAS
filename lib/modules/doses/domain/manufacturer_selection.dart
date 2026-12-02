import 'manufacturer_catalog.dart';
import 'manufacturer_pauta.dart';
import 'pauta_dose_plan.dart';

/// Producto elegido en el catálogo comercial, con la pauta exacta que se usará
/// en la calculadora. La pauta viaja completa para no perder especie, vía,
/// intervalo, unidad, fuente ni estado de revisión al navegar.
class ManufacturerProductSelection {
  const ManufacturerProductSelection(this.product, {this.pauta});

  final ManufacturerProduct product;
  final ManufacturerPauta? pauta;
}

/// Pautas de empaque calculables, sin duplicados exactos.
///
/// Dos filas con la misma especie, cantidad, unidad y referencia no son una
/// elección distinta. La especie sí forma parte de la clave: el mismo producto
/// puede tener una dosis distinta para bovino y porcino.
List<ManufacturerPauta> distinctPackagePautas(
  Iterable<ManufacturerPauta> pautas,
) {
  final result = <ManufacturerPauta>[];
  for (final pauta in pautas) {
    if (!pauta.canCalculate || pauta.calculator != PautaCalculator.package) {
      continue;
    }
    final key =
        '${pauta.species}|${pauta.doseAmount}|'
        '${pauta.doseUnit}|${pauta.doseReference}';
    if (result.any(
      (other) =>
          '${other.species}|${other.doseAmount}|'
              '${other.doseUnit}|${other.doseReference}' ==
          key,
    )) {
      continue;
    }
    result.add(pauta);
  }
  return List.unmodifiable(result);
}

/// Pautas sin duplicados exactos, incluidas las que no son proporcionales.
///
/// La calculadora de cada esquema decide después si puede operar; esta lista
/// solo evita mostrar dos veces la misma fila del fabricante.
List<ManufacturerPauta> distinctPautas(Iterable<ManufacturerPauta> pautas) {
  final result = <ManufacturerPauta>[];
  for (final pauta in pautas) {
    final key =
        '${pauta.species}|${pauta.doseAmount}|${pauta.doseUnit}|'
        '${pauta.doseReference}|${pauta.ruleText}';
    if (result.any(
      (other) =>
          '${other.species}|${other.doseAmount}|${other.doseUnit}|'
              '${other.doseReference}|${other.ruleText}' ==
          key,
    )) {
      continue;
    }
    result.add(pauta);
  }
  return List.unmodifiable(result);
}

/// Indica si la pauta tiene un esquema que la calculadora puede aplicar.
bool pautaCanBeCalculated(ManufacturerPauta pauta) =>
    PautaDosePlan.from(pauta).canCalculate;
