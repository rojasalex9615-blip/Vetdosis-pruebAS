import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/anesthesia/domain/geriatric_anesthesia_catalog.dart';
import 'package:vetdosis_pro/modules/anesthesia/presentation/anesthesia_screen.dart';
import 'package:vetdosis_pro/modules/anesthesia/presentation/geriatric_anesthesia_review.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('catalog preserves source counts and remains excluded from clinical calculation',
      () async {
    final catalog = await GeriatricAnesthesiaCatalog.load();
    expect(catalog.status, 'no_validado');
    expect(catalog.purpose, 'revision_profesores');
    expect(catalog.clinicalCalculationEnabled, isFalse);
    expect(catalog.sections.singleWhere((section) => section.name == 'Dosis')
        .entries, hasLength(80));
    expect(catalog.sections.singleWhere((section) => section.name == 'Alertas')
        .entries, hasLength(24));
    expect(catalog.sections.singleWhere((section) => section.name == 'Monitoreo')
        .entries, hasLength(13));
    expect(catalog.sections.singleWhere((section) => section.name == 'Fuentes')
        .entries, hasLength(6));
    expect(catalog.additionalReferences, hasLength(4));

    final acepromazine = catalog.sections
        .singleWhere((section) => section.name == 'Alertas')
        .entries.first;
    expect(acepromazine.values['Alerta'], contains('CONFLICTO entre fuentes'));
    expect(acepromazine.source, contains('Irish Vet J 2008'));
  });

  testWidgets('anesthesia keeps geriatric assessment and staged plan in one flow',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: AnesthesiaScreen()));
    expect(find.text('Fragilidad (escala y resultado registrado por MVZ)'),
        findsOneWidget);
    expect(find.text('Comorbilidades y función basal'), findsOneWidget);

    await tester.ensureVisible(find.text('Plan anestésico y analgesia'));
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.text('Plan anestésico y analgesia')),
    );
    await tester.pump();
    expect(find.text('Plan por etapas — preanestesia'), findsOneWidget);
    expect(find.text('Plan por etapas — transanestesia'), findsOneWidget);
    expect(find.text('Plan por etapas — recuperación'), findsOneWidget);
  });

  testWidgets(
    'anesthesia opens the non-validated geriatric review',
    (tester) async {
    printOnFailure('[geriatric-review] loading catalog');
    // Cargar el catalogo con runAsync para evitar que los timers de
    // rootBundle queden pendientes en la zona fake async del test,
    // lo que bloqueaba pumpWidget indefinidamente.
    GeriatricAnesthesiaCatalog? loaded;
    await tester.runAsync(() async {
      loaded = await GeriatricAnesthesiaCatalog.load();
    });
    final catalog = loaded!;
    printOnFailure('[geriatric-review] catalog loaded');
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      home: AnesthesiaScreen(geriatricCatalog: catalog),
    ));
    await tester.pumpAndSettle(const Duration(seconds: 10));
    printOnFailure('[geriatric-review] anesthesia mounted');

    await tester.ensureVisible(find.text('Revisión geriátrica (solo referencia)'));
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(find.text('Revisión geriátrica (solo referencia)')),
    );
    printOnFailure('[geriatric-review] review tab tapped');
    await tester.pumpAndSettle(const Duration(seconds: 10));
    printOnFailure('[geriatric-review] review rendered');

    expect(find.byType(GeriatricAnesthesiaReview), findsOneWidget);
    expect(find.textContaining('no validado'), findsOneWidget);
    expect(
      find.textContaining('no prescribe, calcula ni se incorpora automáticamente'),
      findsOneWidget,
    );
    expect(find.text('24 registros visibles'), findsOneWidget);
    expect(find.byKey(const ValueKey('geriatric-category-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('geriatric-species-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('geriatric-phase-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('geriatric-source-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('geriatric-status-filter')), findsOneWidget);
    },
    timeout: const Timeout(Duration(seconds: 120)),
  );
}
