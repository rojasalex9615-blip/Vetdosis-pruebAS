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

  testWidgets('existing anesthesia navigation opens read-only review with filters',
      (tester) async {
    final catalog = await GeriatricAnesthesiaCatalog.load();
    await tester.pumpWidget(MaterialApp(
      home: AnesthesiaScreen(geriatricCatalog: catalog),
    ));
    await tester.tap(find.text('Revisión geriátrica (solo referencia)'));
    await tester.pump();

    expect(find.byType(GeriatricAnesthesiaReview), findsOneWidget);
    expect(find.textContaining('no validado'), findsOneWidget);
    expect(find.textContaining('no se incorpora automáticamente'), findsOneWidget);
    expect(find.text('24 registros visibles'), findsOneWidget);
    expect(find.textContaining('CONFLICTO entre fuentes'), findsOneWidget);
    expect(find.textContaining('Irish Vet J 2008'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('geriatric-category-filter')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Dosis').last);
    await tester.pump();
    expect(find.text('80 registros visibles'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('geriatric-species-filter')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Gato').last);
    await tester.pump();
    expect(find.textContaining('Especie: Gato'), findsWidgets);
  });

  testWidgets('preanesthetic review fields remain in the existing form',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MaterialApp(home: AnesthesiaScreen()));
    expect(find.text('Fragilidad (escala y resultado registrado por MVZ)'),
        findsOneWidget);
    expect(find.text('Comorbilidades y función basal'), findsOneWidget);

    await tester.tap(find.text('Plan anestésico y analgesia'));
    await tester.pump();
    expect(find.text('Plan por etapas — preanestesia'), findsOneWidget);
    expect(find.text('Plan por etapas — transanestesia'), findsOneWidget);
    expect(find.text('Plan por etapas — recuperación'), findsOneWidget);
  });
}
