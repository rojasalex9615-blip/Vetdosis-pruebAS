/// Búsqueda transversal de la app (UX03).
///
/// El dominio no conoce permisos ni repositorios: la cáscara le entrega solo
/// los apartados que la persona puede ver y él ordena lo que recibe. Un
/// resultado no transporta datos clínicos: lleva un título, una pista y el
/// destino que se abre, donde siguen aplicándose los permisos del servidor.
library;

/// Dónde se buscó. El orden es el de los grupos en pantalla.
enum SearchScope {
  patients('Pacientes', 'Paciente'),
  owners('Tutores', 'Tutor'),
  appointments('Agenda', 'Cita'),
  inventory('Inventario', 'Producto'),
  catalog('Vademécum', 'Medicamento'),
  destinations('Apartados', 'Apartado');

  const SearchScope(this.label, this.singular);
  final String label, singular;
}

/// Menos de dos letras coincide con casi todo y no ayuda a nadie.
const universalSearchMinimumChars = 2;

const _accents = <String, String>{
  'á': 'a',
  'é': 'e',
  'í': 'i',
  'ó': 'o',
  'ú': 'u',
  'ü': 'u',
  'ñ': 'n',
};

/// Minúsculas, sin acentos y sin puntuación: «Pequeñas» y «pequenas» buscan
/// igual, y «Na+» no obliga a escribir el signo.
String normalizeSearchText(String value) {
  var text = value.toLowerCase();
  for (final pair in _accents.entries) {
    text = text.replaceAll(pair.key, pair.value);
  }
  return text.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}

List<String> _tokens(String query) =>
    normalizeSearchText(query).split(' ').where((t) => t.isNotEmpty).toList();

bool _startsWord(String text, String query) {
  var from = 0;
  while (true) {
    final index = text.indexOf(query, from);
    if (index < 0) return false;
    if (index == 0 || text[index - 1] == ' ') return true;
    from = index + 1;
  }
}

/// Un resultado de la búsqueda: lo que se ve y el destino que se abre.
///
/// [route] es el nombre de apartado del armazón (`Pacientes`, `Agenda`…);
/// [patientId] abre el expediente de ese paciente al entrar a `Pacientes`.
class SearchHit {
  const SearchHit({
    required this.scope,
    required this.title,
    this.subtitle,
    this.route,
    this.patientId,
    this.keywords = const [],
  });

  final SearchScope scope;
  final String title;
  final String? subtitle;
  final String? route;
  final String? patientId;

  /// Texto que se puede escribir para llegar aquí sin verlo: código de barras,
  /// teléfono del tutor, principio activo, sinónimo del apartado.
  final List<String> keywords;

  String get searchableText =>
      normalizeSearchText('$title ${subtitle ?? ''} ${keywords.join(' ')}');
}

class SearchGroup {
  const SearchGroup(this.scope, this.hits, this.total);

  final SearchScope scope;

  /// Los que se pintan (como mucho el límite por apartado).
  final List<SearchHit> hits;

  /// Todos los que coinciden en este apartado, aunque no se pinten.
  final int total;
}

class SearchOutcome {
  const SearchOutcome({
    required this.query,
    this.groups = const [],
    this.tooShort = false,
  });

  final String query;
  final List<SearchGroup> groups;

  /// La consulta no llega al mínimo: no se busca, se pide más texto.
  final bool tooShort;

  bool get isEmpty => groups.isEmpty;

  int get total => groups.fold(0, (sum, group) => sum + group.total);

  List<SearchHit> get hits => [for (final group in groups) ...group.hits];
}

/// Índice de los resultados ya filtrados por permisos.
///
/// Se construye una vez por carga: teclear no debe volver a normalizar dos mil
/// medicamentos en cada pulsación.
class UniversalSearchIndex {
  UniversalSearchIndex(Iterable<SearchHit> hits)
    : _entries = [
        for (final hit in hits)
          (
            hit: hit,
            text: hit.searchableText,
            title: normalizeSearchText(hit.title),
          ),
      ];

  final List<({SearchHit hit, String text, String title})> _entries;

  bool get isEmpty => _entries.isEmpty;

  int get length => _entries.length;

  SearchOutcome search(String query, {int limitPerScope = 6}) {
    final normalized = normalizeSearchText(query);
    final tokens = _tokens(query);
    if (normalized.isEmpty) {
      return SearchOutcome(query: query);
    }
    if (normalized.length < universalSearchMinimumChars) {
      return SearchOutcome(query: query, tooShort: true);
    }

    final byScope = <SearchScope, List<({SearchHit hit, int score})>>{};
    for (final entry in _entries) {
      final score = _score(normalized, tokens, entry.text, entry.title);
      if (score == null) continue;
      (byScope[entry.hit.scope] ??= []).add((hit: entry.hit, score: score));
    }

    final groups = <SearchGroup>[];
    for (final scope in SearchScope.values) {
      final matches = byScope[scope];
      if (matches == null || matches.isEmpty) continue;
      matches.sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        if (byScore != 0) return byScore;
        final byTitle = normalizeSearchText(
          a.hit.title,
        ).compareTo(normalizeSearchText(b.hit.title));
        if (byTitle != 0) return byTitle;
        return (a.hit.subtitle ?? '').compareTo(b.hit.subtitle ?? '');
      });
      groups.add(
        SearchGroup(scope, [
          for (final match in matches.take(limitPerScope)) match.hit,
        ], matches.length),
      );
    }
    return SearchOutcome(query: query, groups: groups);
  }

  /// Puntúa un resultado o devuelve nulo si no coincide.
  ///
  /// Todas las palabras de la consulta deben aparecer (AND): escribir «perro
  /// moquillo» no debe devolver todos los perros. El orden premia el título
  /// sobre la pista, y el principio de palabra sobre el interior.
  int? _score(String query, List<String> tokens, String text, String title) {
    for (final token in tokens) {
      if (!text.contains(token)) return null;
    }
    var score = 0;
    if (title == query) {
      score = 1000;
    } else if (title.startsWith(query)) {
      score = 700;
    } else if (_startsWord(title, query)) {
      score = 500;
    } else if (title.contains(query)) {
      score = 350;
    } else if (text.contains(query)) {
      score = 200;
    } else {
      score = 100;
    }
    for (final token in tokens) {
      if (title.contains(token)) score += 10;
    }
    // A igualdad de coincidencia, el título corto suele ser el exacto.
    return score - title.length ~/ 20;
  }
}

/// Sinónimos que la gente escribe y que el nombre del apartado no contiene.
///
/// No son resultados nuevos: solo hacen llegar a los apartados que ya existen.
const searchDestinationAliases = <String, List<String>>{
  'Agenda': ['cita', 'citas', 'calendario'],
  'Pacientes': ['expediente', 'expedientes', 'historia clinica'],
  'Hospitalización': ['internado', 'ingreso', 'estancia'],
  'Urgencias y cuidados críticos': ['urgencia', 'emergencia', 'rcp'],
  'Vademécum': ['medicamento', 'medicamentos', 'farmaco', 'dosis', 'pauta'],
  'Cálculo rápido': ['dosis', 'calculadora'],
  'Inventario': ['producto', 'productos', 'existencias', 'stock'],
  'Receta': ['receta', 'prescripcion', 'recetario'],
  'Caja': ['cobro', 'cobros', 'turno', 'corte'],
  'Estadísticas': ['reporte', 'reportes', 'resumen'],
  'Modo revisión': ['revision', 'validacion', 'catalogo'],
  'Mi cuenta y clínicas': ['cuenta', 'perfil', 'clinica'],
  'Ajustes': ['configuracion', 'preferencias'],
};
