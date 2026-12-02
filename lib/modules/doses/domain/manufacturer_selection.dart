import 'manufacturer_catalog.dart';
import 'manufacturer_pauta.dart';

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
