import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/calculations/data/reference_library_repository.dart';
import 'package:vetdosis_pro/modules/calculations/presentation/consolidated_reference_screen.dart';

class Fixture implements ConsolidatedReferenceRepository {
  final calls = <String>[];

  @override
  Future<ReferenceLibraryPage> listConsolidated(
    String clinicId, String section, String search, int offset, {
    String? parentKey,
  }) async {
    calls.add('$section:$search:$offset:${parentKey ?? ""}');
    return ReferenceLibraryPage([
      {
        'source_key': 'plm:example',
        'title': parentKey == null ? 'Producto de prueba' : 'Pauta de prueba',
        'source': 'Fuente ficticia',
        'detail': {'manufacturer': 'Fabricante ficticio'},
      },
    ], 1);
  }
}

void main() {
  testWidgets('documentary browser queries product and linked regimen', (tester) async {
    final fixture = Fixture();
    await tester.pumpWidget(MaterialApp(home: ConsolidatedReferenceScreen(
      repository: fixture, clinicId: 'fixture',
    )));
    await tester.pumpAndSettle();
    expect(fixture.calls, ['products::0:']);
    expect(find.text('Producto de prueba'), findsOneWidget);
    expect(find.textContaining('No revisado / no validado'), findsWidgets);
    await tester.tap(find.text('Producto de prueba'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Consultar pautas relacionadas'));
    await tester.tap(find.text('Consultar pautas relacionadas'));
    await tester.pumpAndSettle();
    expect(fixture.calls.last, 'regimens::0:plm:example');
    expect(find.text('Pauta de prueba'), findsOneWidget);
  });
}
