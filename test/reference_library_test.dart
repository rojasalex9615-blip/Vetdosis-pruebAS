import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/calculations/data/reference_library_repository.dart';
import 'package:vetdosis_pro/modules/calculations/presentation/reference_library_screen.dart';

class LibraryFixture implements ReferenceLibraryRepository {
  final sections = <String>[];
  final searches = <String>[];

  @override
  Future<ReferenceLibraryPage> list(String clinicId, String section, String search, int offset) async {
    sections.add(section);
    searches.add(search);
    if (search == 'Tilapia') {
      return ReferenceLibraryPage([
        {
          'id': 'oxygen', 'species': 'Tilapia', 'parameter': 'Oxígeno disuelto',
          'transcripcion': '>4', 'unit': 'mg/L', 'review_state': 'pendiente',
        },
      ], 1);
    }
    if (section == 'laboratorio') {
      return ReferenceLibraryPage([
        {
          'id': 'lab-1', 'species': 'Canino', 'parameter': 'Albúmina',
          'min_value': '2.3', 'max_value': '3.8', 'unit': 'g/dL',
          'source_title': 'Método A', 'review_state': 'pendiente', 'alternatives': 2, 'distinct_intervals': 2,
        },
      ], 1);
    }
    return ReferenceLibraryPage([
      {
        'id': 'temp-1', 'species': 'Canino', 'parameter': 'Temperatura rectal',
        'min_value': '37.5', 'max_value': '39.2', 'unit': '°C',
        'source_title': 'Merck Veterinary Manual',
        'review_state': 'fuente_contrastada_pendiente_mvz', 'alternatives': 2, 'distinct_intervals': 2,
      },
    ], 1);
  }
}

void main() {
  test('Equivalencias domésticas no fusionan taxones exóticos', () {
    expect(referenceSpeciesKey('Canina'), referenceSpeciesKey('Perro'));
    expect(referenceSpeciesKey('Cerdo'), referenceSpeciesKey('Porcinos'));
    expect(referenceSpeciesKey('Hámster no especificado'), isNot(referenceSpeciesKey('Hámster sirio')));
  });
  testWidgets('Actualiza especie y conserva unidad de límite literal', (tester) async {
    final fixture = LibraryFixture();
    Widget screen(String search) => MaterialApp(home: ReferenceLibraryScreen(
      repository: fixture, clinicId: 'synthetic-clinic', initialSearch: search,
    ));
    await tester.pumpWidget(screen('Canino'));
    expect(find.text('Biblioteca de referencias'), findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pumpWidget(screen('Tilapia'));
    await tester.pumpAndSettle();
    expect(fixture.searches.last, 'Tilapia');
    expect(find.text('>4 mg/L'), findsOneWidget);
    expect(find.text('No revisado'), findsOneWidget);
    expect(find.textContaining('Temperatura rectal'), findsNothing);
  });
  testWidgets('Abre con búsqueda contextual', (tester) async {
    final fixture = LibraryFixture();
    await tester.pumpWidget(MaterialApp(home: ReferenceLibraryScreen(repository: fixture, clinicId: 'synthetic-clinic', initialSearch: 'Canino')));
    await tester.pumpAndSettle();
    expect(fixture.searches.first, 'Canino');
  });
  testWidgets('El panel incrustado muestra las constantes guardadas sin pestañas', (tester) async {
    final fixture = LibraryFixture();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: ReferenceLibraryPanel(
        repository: fixture, clinicId: 'synthetic-clinic', showSections: false,
      ),
    ))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Temperatura rectal'), findsOneWidget);
    expect(find.text('1 referencias encontradas'), findsOneWidget);
    expect(find.text('Laboratorio'), findsNothing);
    expect(fixture.sections, ['fisiologia']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Shows sourced alternatives without automatic patient classification', (tester) async {
    final fixture = LibraryFixture();
    await tester.pumpWidget(MaterialApp(home: ReferenceLibraryScreen(
      repository: fixture, clinicId: 'synthetic-clinic',
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('Merck Veterinary Manual'), findsOneWidget);
    expect(find.text('No revisado'), findsNothing);
    expect(find.textContaining('2 intervalos distintos'), findsOneWidget);
    expect(find.textContaining('Dentro del rango'), findsNothing);
    await tester.tap(find.text('Laboratorio'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Albúmina'), findsOneWidget);
    expect(find.text('No revisado'), findsOneWidget);
    expect(fixture.sections, ['fisiologia', 'laboratorio']);
  });
}
