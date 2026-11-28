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
