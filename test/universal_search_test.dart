import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/core/domain/section_catalog.dart';
import 'package:vetdosis_pro/modules/search/domain/universal_search.dart';

SearchHit hit(
  SearchScope scope,
  String title, {
  String? subtitle,
  String? route,
  String? patientId,
  List<String> keywords = const [],
}) => SearchHit(
  scope: scope,
  title: title,
  subtitle: subtitle,
  route: route,
  patientId: patientId,
  keywords: keywords,
);

final fixture = UniversalSearchIndex([
  hit(
    SearchScope.patients,
    'Luna',
    subtitle: 'Canino · Labrador · Tutor: Ana Pérez',
    route: 'Pacientes',
    patientId: 'p1',
    keywords: ['Ana Pérez', '5551234567'],
  ),
  hit(
    SearchScope.patients,
    'Lunático',
    subtitle: 'Felino',
    route: 'Pacientes',
    patientId: 'p2',
  ),
  hit(
    SearchScope.owners,
    'Ana Pérez',
    route: 'Pacientes',
    keywords: ['5551234567', 'ana@example.com'],
  ),
  hit(
    SearchScope.appointments,
    'Luna',
    subtitle: '6 dic 2026, 10:00 · Consulta',
    route: 'Agenda',
  ),
  hit(
    SearchScope.inventory,
    'Lunavit',
    subtitle: 'Disponible: 3 frascos',
    route: 'Inventario',
    keywords: ['7501234567890'],
  ),
  hit(
    SearchScope.catalog,
    'Meloxicam',
    route: 'Vademécum',
    keywords: ['antiinflamatorio', 'sin validar'],
  ),
  hit(
    SearchScope.destinations,
    'Vademécum',
    subtitle: 'Medicamentos y herramientas',
    route: 'Vademécum',
    keywords: ['medicamento'],
  ),
]);

void main() {
  test('normaliza acentos, eñes y puntuación', () {
    expect(normalizeSearchText('  Pérez  '), 'perez');
    expect(normalizeSearchText('Pequeñas especies'), 'pequenas especies');
    expect(normalizeSearchText('Na+ 20 mEq/L'), 'na 20 meq l');
  });

  test('menos de dos letras no busca y lo dice', () {
    final outcome = fixture.search('l');
    expect(outcome.tooShort, isTrue);
    expect(outcome.groups, isEmpty);
    expect(fixture.search('   ').tooShort, isFalse);
    expect(fixture.search('   ').isEmpty, isTrue);
  });

  test('agrupa por apartado en el orden del enum', () {
    final outcome = fixture.search('luna');
    expect(outcome.groups.map((g) => g.scope), [
      SearchScope.patients,
      SearchScope.appointments,
      SearchScope.inventory,
    ]);
  });

  test('el título exacto va antes que el que empieza igual', () {
    final outcome = fixture.search('luna');
    final patients = outcome.groups.first;
    expect(patients.hits.map((h) => h.title), ['Luna', 'Lunático']);
    expect(patients.total, 2);
  });

  test('busca en pistas y palabras clave sin acentos', () {
    final owners = fixture.search('perez').groups.firstWhere(
      (g) => g.scope == SearchScope.owners,
    );
    expect(owners.hits.single.title, 'Ana Pérez');
    final patients = fixture.search('perez').groups.firstWhere(
      (g) => g.scope == SearchScope.patients,
    );
    expect(patients.hits.single.patientId, 'p1');
    expect(fixture.search('5551234567').total, 2);
    expect(fixture.search('7501234567890').groups.single.scope,
        SearchScope.inventory);
  });

  test('todas las palabras deben aparecer (AND)', () {
    expect(fixture.search('luna felino').groups.single.hits.single.title,
        'Lunático');
    expect(fixture.search('luna moquillo').isEmpty, isTrue);
  });

  test('un apartado recorta a su límite y conserva el total', () {
    final index = UniversalSearchIndex([
      for (var i = 0; i < 10; i++)
        hit(SearchScope.patients, 'Perro $i', route: 'Pacientes'),
    ]);
    final group = index.search('perro', limitPerScope: 3).groups.single;
    expect(group.hits, hasLength(3));
    expect(group.total, 10);
  });

  test('un resultado lleva el destino que abre, no datos clínicos', () {
    final patients = fixture.search('luna').groups.first.hits.first;
    expect(patients.route, 'Pacientes');
    expect(patients.patientId, 'p1');
    expect(patients.subtitle, isNotNull);
  });

  test('los sinónimos solo llevan a apartados que existen', () {
    final pages = {
      for (final group in sectionGroups) ...group.pages,
    };
    for (final page in searchDestinationAliases.keys) {
      expect(pages, contains(page), reason: '«$page» no es un apartado');
    }
  });

  test('«medicamento» encuentra el vademécum sin inventar resultados', () {
    final outcome = fixture.search('medicamento');
    expect(outcome.groups.single.scope, SearchScope.destinations);
    expect(outcome.groups.single.hits.single.route, 'Vademécum');
  });
}
