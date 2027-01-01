import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/ai/domain/ai_repository.dart';
import 'package:vetdosis_pro/modules/ai/domain/local_action.dart';
import 'package:vetdosis_pro/modules/ai/presentation/ai_screen.dart';
import 'package:vetdosis_pro/modules/ai/presentation/local_tools.dart';
import 'ai_plans_test.dart' show AiFake, personal;

class _ProposalFake extends AiFake implements AiActionRepository {
  int calls = 0;
  String? proposed = 'reference';
  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async {
    final data = await super.dashboard(clinic);
    data['connections'] = [
      {'id':'fixture-connection','provider':'google','scope':'personal'},
    ];
    return data;
  }
  @override
  Future<List<Map<String, dynamic>>> models(String connection) async => [
    {'id':'fixture-model','name':'Modelo ficticio'},
  ];
  @override
  Future<String?> proposeAction(String chat,String connection,String model,
    String message,String operation,bool personal,bool team,String actionKind) async {
    expect(personal,false);
    expect(team,false);
    expect(actionKind,'reference');
    calls++;
    return proposed;
  }
}

void main() {
  testWidgets('public model proposal cannot open local tool without explicit consent and subsequent confirmation', (tester) async {
    if (!modelActionBridgeBetaEnabled || !modelActionBridgeEnabled) return;
    tester.view.physicalSize=const Size(400,1100);
    tester.view.devicePixelRatio=1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _ProposalFake();
    final opened = <LocalAction>[];
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(
      child:AiScreen(repository:repo,member:personal,
        localTools:LocalTools({LocalTarget.reference},(context,action) async {opened.add(action);}),
      ),
    ))));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton,'Historial'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mi chat'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Opciones del chat'));
    await tester.tap(find.byTooltip('Opciones del chat'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gemini (Google) · Solo mi cuenta').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modelo ficticio').last);
    await tester.pumpAndSettle();
    tester.state<NavigatorState>(find.byType(Navigator).first).pop();
    await tester.pumpAndSettle();
    final message=find.byType(TextField).last;
    await tester.ensureVisible(message);
    await tester.enterText(message,'Busca principio activo meloxicam');
    await tester.pumpAndSettle();
    final opt=find.widgetWithText(SwitchListTile,'Solicitar propuesta al modelo');
    await tester.ensureVisible(opt);
    await tester.tap(opt);
    await tester.pumpAndSettle();
    final send=find.byKey(const ValueKey('ai-send'));
    expect(tester.widget<InkWell>(send).onTap,isNull);
    final consent=find.widgetWithText(CheckboxListTile,
      'Autorizo enviar únicamente el tipo de acción al proveedor seleccionado, sin nombres, fechas, consultas, historial ni datos clínicos.');
    await tester.ensureVisible(consent);
    await tester.tap(consent);
    await tester.pumpAndSettle();
    await tester.ensureVisible(send);
    await tester.tap(send);
    // Pending confirmation keeps the progress animation active. Advance only
    // through the dialog entrance rather than waiting for the spinner to stop.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(repo.calls,1);
    expect(opened,isEmpty);
    expect(find.text('Propuesta del modelo'),findsOneWidget);
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(opened.single.target,LocalTarget.reference);
    expect(opened.single.query,'meloxicam');
    expect(tester.takeException(),isNull);
  });
}
