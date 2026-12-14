import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/ai/presentation/ai_screen.dart';

import 'ai_plans_test.dart' show AiFake, personal;

class _ProviderOptionsFake extends AiFake {
  bool configured = false;
  int modelLookups = 0;
  final List<List<String>> saves = [];

  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async {
    final data = await super.dashboard(clinic);
    data['connections'] = [
      if (configured)
        {'id': 'synthetic-connection', 'provider': 'google', 'scope': 'personal'},
    ];
    return data;
  }

  @override
  Future<void> saveKey(
    String provider,
    String scope,
    String clinic,
    String key,
  ) async {
    saves.add([provider, scope, clinic, key]);
    configured = true;
  }

  @override
  Future<List<Map<String, dynamic>>> models(String connection) async {
    if (connection != 'synthetic-connection') throw StateError('wrong ID');
    modelLookups++;
    return [
      {'id': 'fixture-model-id', 'name': 'Modelo ficticio'},
    ];
  }
}

Future<void> _openOptions(
  WidgetTester tester,
  _ProviderOptionsFake repository,
) async {
  tester.view.physicalSize = const Size(360, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: AiScreen(repository: repository, member: personal),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(OutlinedButton, 'Historial'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Mi chat'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Opciones del chat'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Empty chat options open existing key setup and refresh', (
    tester,
  ) async {
    final repository = _ProviderOptionsFake();
    await _openOptions(tester, repository);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.textContaining('Aún no hay proveedores'), findsOneWidget);
    await tester.tap(find.text('Agregar proveedor / clave'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'fixture-only-not-a-key');
    await tester.tap(find.text('Guardar clave'));
    await tester.pumpAndSettle();
    expect(repository.saves, [
      ['google', 'personal', 'personal', 'fixture-only-not-a-key'],
    ]);
    expect(find.text('fixture-only-not-a-key'), findsNothing);
    expect(find.text('Proveedor'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(repository.modelLookups, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Select a configured provider and a listed model explicitly', (
    tester,
  ) async {
    final repository = _ProviderOptionsFake()..configured = true;
    await _openOptions(tester, repository);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gemini (Google) · Solo mi cuenta').last);
    await tester.pumpAndSettle();
    expect(repository.modelLookups, 1);
    expect(find.text('Modelo'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modelo ficticio').last);
    await tester.pumpAndSettle();
    expect(find.text('Modelo ficticio'), findsOneWidget);
    expect(repository.saves, isEmpty);
    expect(tester.takeException(), isNull);
  });
}
