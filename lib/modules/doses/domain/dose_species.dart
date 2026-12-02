import 'manufacturer_pauta.dart';

/// Only explicit species aliases; unknown names never inherit another species.
String doseSpeciesKey(String value) {
  var key = value.trim().toLowerCase();
  for (final pair in const {
    'á': 'a',
    'é': 'e',
    'í': 'i',
    'ó': 'o',
    'ú': 'u',
    'ü': 'u',
    'ñ': 'n',
  }.entries) {
    key = key.replaceAll(pair.key, pair.value);
  }
  key = key.replaceAll(RegExp('[^a-z]'), '');
  return switch (key) {
    'perro' || 'perros' || 'canino' || 'caninos' => 'perro',
    'gato' || 'gatos' || 'felino' || 'felinos' => 'gato',
    'caballo' || 'caballos' || 'equino' || 'equinos' => 'equino',
    'bovino' || 'bovinos' || 'bovina' || 'bovinas' => 'bovino',
    'conejo' || 'conejos' => 'conejo',
    'cuyo' ||
    'cuyos' ||
    'cuy' ||
    'cobayo' ||
    'cobaya' ||
    'conejillodeindias' => 'cuyo',
    'huron' || 'hurones' => 'huron',
    'reptil' || 'reptiles' => 'reptil',
    _ => key,
  };
}

/// Especie del vademécum farmacológico (Ramsey) que corresponde a un texto de
/// especie del fabricante. Devuelve null cuando la fuente no tiene pautas para
/// esa especie; no se extrapola de otra.
String? ramseySpeciesFor(String value) {
  const byGroup = {
    'Caninos': 'Perro',
    'Felinos': 'Gato',
    'Bovinos': 'Bovino',
    'Equinos': 'Equino',
    'Conejos': 'Conejo',
    'Reptiles': 'Reptil',
  };
  for (final group in gruposDeEspecie(value)) {
    final species = byGroup[group];
    if (species != null) return species;
  }
  return null;
}
