import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/search/domain/universal_search.dart';
import 'package:vetdosis_pro/modules/search/presentation/universal_search_screen.dart';

final hits = <SearchScope, List<SearchHit>>{
  SearchScope.patients: const [
    SearchHit(
      scope: SearchScope.patients,
      title: 'Luna',
      subtitle: 'Canino · Tutor: Ana Pérez',
      route: 'Pacientes',
      patientId: 'p1',
      keywords: ['5551234567'],
    ),
    SearchHit(
      scope: SearchScope.patients,
      title: 'Michi',
      subtitle: 'Felino',
      route: 'Pacientes',
      patientId: 'p2',
    ),
  ],
  SearchScope.inventory: const [
    SearchHit(
      scope: SearchScope.inventory,
      title: 'Lunavit',
      subtitle: 'Disponible: 3 frascos',
      route: 'Inventario',
    ),
  ],
  SearchScope.destinations: const [
    SearchHit(
      scope: SearchScope.destinations,
      title: 'Vademécum',
      subtitle: 'Medicamentos y herramientas',
      route: 'Vademécum',
      keywords: ['medicamento'],
    ),
  ],
};

class Loader {
  Loader({this.fail = const {}});
  final Set<SearchScope> fail;
  final List<SearchScope> requested = [];

  Future<List<SearchHit>> call(SearchScope scope) async {
    requested.add(scope);
    if (fail.contains(scope)) throw StateError('sin permisos');
    return hits[scope] ?? const [];
  }
}

Future<void> open(
  WidgetTester tester, {
  required Loader loader,
  required List<SearchScope> scopes,
  Set<SearchScope> unavailable = const {},
  bool offline = false,
  void Function(SearchHit)? onOpen,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => UniversalSearchScreen(
                    scopes: scopes,
                    unavailable: unavailable,
                    offline: offline,
                    load: loader.call,
                    onOpen: onOpen ?? (_) {},
                  ),
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('invalida resultados visibles y respuestas tardías al cambiar acceso', (tester) async {
    final valid = ValueNotifier<bool>(true);
    final pending = Completer<List<SearchHit>>();
    SearchHit? opened;
    await tester.pumpWidget(MaterialApp(
      home: UniversalSearchScreen(
        scopes: const [SearchScope.patients, SearchScope.inventory],
        load: (scope) async => scope == SearchScope.patients
            ? hits[scope]!
            : await pending.future,
        sessionChanges: valid,
        isSessionCurrent: () => valid.value,
        onOpen: (hit) => opened = hit,
      ),
    ));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('universal-search-field')), 'luna');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Luna'), findsOneWidget);
    valid.value = false;
    await tester.pump();
    expect(find.text('Luna'), findsNothing);
    expect(find.textContaining('El acceso cambió'), findsOneWidget);
    pending.complete(hits[SearchScope.inventory]!);
    valid.value = true;
    await tester.pumpAndSettle();
    expect(find.text('Lunavit'), findsNothing);
    expect(find.byKey(const ValueKey('universal-search-field')), findsNothing);
    expect(opened, isNull);
    await tester.pumpWidget(const SizedBox());
    valid.dispose();
  });

  testWidgets('solo consulta los apartados que recibe', (tester) async {
    final loader = Loader();
    await open(
      tester,
      loader: loader,
      scopes: const [SearchScope.patients, SearchScope.destinations],
    );
    expect(loader.requested.toSet(), {
      SearchScope.patients,
      SearchScope.destinations,
    });
    expect(loader.requested, isNot(contains(SearchScope.inventory)));
    expect(find.text('Buscando…'), findsNothing);
  });

  testWidgets('antes de escribir dice dónde busca y cuánto cargó', (
    tester,
  ) async {
    await open(
      tester,
      loader: Loader(),
      scopes: const [SearchScope.patients, SearchScope.inventory],
    );
    expect(find.textContaining('Se busca en:'), findsOneWidget);
    expect(find.text('Pacientes · 2'), findsOneWidget);
    expect(find.text('Inventario · 1'), findsOneWidget);
  });

  testWidgets('una letra pide más texto en vez de buscar', (tester) async {
    await open(
      tester,
      loader: Loader(),
      scopes: const [SearchScope.patients],
    );
    expect(find.text('Buscar en la clínica'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('universal-search-field')),
      'l',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.textContaining('Escribe al menos 2 letras'), findsOneWidget);
    expect(find.text('Luna'), findsNothing);
  });

  testWidgets('agrupa los resultados y respeta el orden de apartados', (
    tester,
  ) async {
    await open(
      tester,
      loader: Loader(),
      scopes: const [
        SearchScope.patients,
        SearchScope.inventory,
        SearchScope.destinations,
      ],
    );
    await tester.enterText(
      find.byKey(const ValueKey('universal-search-field')),
      'luna',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Pacientes · 1'), findsOneWidget);
    expect(find.text('Inventario · 1'), findsOneWidget);
    expect(find.text('Luna'), findsOneWidget);
    expect(find.text('Lunavit'), findsOneWidget);
    expect(find.text('Vademécum'), findsNothing);
  });

  testWidgets('los chips filtran por apartado', (tester) async {
    await open(
      tester,
      loader: Loader(),
      scopes: const [SearchScope.patients, SearchScope.inventory],
    );
    await tester.enterText(
      find.byKey(const ValueKey('universal-search-field')),
      'luna',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Todo (2)'), findsOneWidget);
    await tester.tap(find.text('Inventario (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Lunavit'), findsOneWidget);
    expect(find.text('Luna'), findsNothing);
  });

  testWidgets('el filtro de apartado se suelta si la búsqueda deja de tenerlo', (
    tester,
  ) async {
    await open(
      tester,
      loader: Loader(),
      scopes: const [SearchScope.patients, SearchScope.inventory],
    );
    await tester.enterText(
      find.byKey(const ValueKey('universal-search-field')),
      'luna',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inventario (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Lunavit'), findsOneWidget);
    expect(find.text('Luna'), findsNothing);

    // «michi» ya no coincide con Inventario y solo queda el grupo de
    // Pacientes: el filtro viejo no debe ocultar el resultado válido.
    await tester.enterText(
      find.byKey(const ValueKey('universal-search-field')),
      'michi',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Michi'), findsOneWidget);
    expect(find.text('Lunavit'), findsNothing);
    expect(find.textContaining('Sin coincidencias'), findsNothing);
  });

  testWidgets('abrir un resultado avisa al armazón y cierra el buscador', (
    tester,
  ) async {
    SearchHit? opened;
    final loader = Loader();
    await open(
      tester,
      loader: loader,
      scopes: const [SearchScope.patients],
      onOpen: (hit) => opened = hit,
    );
    await tester.enterText(
      find.byKey(const ValueKey('universal-search-field')),
      'luna',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('search-hit:patients:p1:Luna')));
    await tester.pumpAndSettle();
    expect(opened?.patientId, 'p1');
    expect(opened?.route, 'Pacientes');
    expect(find.text('abrir'), findsOneWidget);
  });

  testWidgets('un apartado que falla se nombra sin tumbar los demás', (
    tester,
  ) async {
    await open(
      tester,
      loader: Loader(fail: {SearchScope.inventory}),
      scopes: const [SearchScope.patients, SearchScope.inventory],
    );
    expect(
      find.textContaining('No se pudo consultar inventario'),
      findsOneWidget,
    );
    expect(find.text('Pacientes · 2'), findsOneWidget);
  });

  testWidgets('sin conexión nombra los apartados que no consulta', (
    tester,
  ) async {
    await open(
      tester,
      loader: Loader(),
      scopes: const [SearchScope.destinations],
      unavailable: const {SearchScope.patients, SearchScope.inventory},
      offline: true,
    );
    expect(
      find.textContaining('No se consulta ahora: Pacientes, Inventario.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Sin conexión: se busca en los apartados'),
      findsOneWidget,
    );
  });

  testWidgets('sin coincidencias lo dice con el texto buscado', (tester) async {
    await open(
      tester,
      loader: Loader(),
      scopes: const [SearchScope.patients],
    );
    await tester.enterText(
      find.byKey(const ValueKey('universal-search-field')),
      'zebra',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sin coincidencias para «zebra»'), findsOneWidget);
  });

  testWidgets('mientras carga lo anuncia con texto, no con un giro', (
    tester,
  ) async {
    final pending = Completer<List<SearchHit>>();
    await tester.pumpWidget(
      MaterialApp(
        home: UniversalSearchScreen(
          scopes: const [SearchScope.patients],
          load: (_) => pending.future,
          onOpen: (_) {},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Buscando…'), findsOneWidget);
    pending.complete(const []);
    await tester.pumpAndSettle();
    expect(find.text('Buscando…'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
