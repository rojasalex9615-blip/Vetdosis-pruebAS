import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:vetdosis_pro/core/widgets/workspace_panel.dart';
import 'package:vetdosis_pro/modules/operations/presentation/productivity_screen.dart';
import 'package:vetdosis_pro/modules/clinic_registers/clinic_register_repository.dart';
import 'package:vetdosis_pro/modules/clinic_registers/clinic_register_screen.dart';
import 'package:vetdosis_pro/vet_ui/vet_components.dart';
import 'package:vetdosis_pro/vet_ui/vet_theme.dart';
import 'productivity_test.dart' as planning;
import 'clinic_register_screen_test.dart' as register;
import 'support/fake_auth.dart' as auth;

class DeniedPlanner extends planning.ProductivityFake {
  @override
  Future<Map<String,dynamic>> productivity(String clinic, String week) async =>
      throw const PostgrestException(message:'team_access_required',code:'P0001');
}
class DeniedProtocol extends register.RegisterFake {
  @override
  Future<ClinicRegisterPage> list(String clinic, ClinicRegisterKind kind, int offset) async =>
      throw const PostgrestException(message:'explicit_permission_required',code:'P0001');
}

void main() {
  testWidgets('action grids reflow without clipping or enabling disabled actions', (tester) async {
    tester.view.devicePixelRatio=1;
    tester.view.physicalSize=const Size(320,800);
    addTearDown(tester.view.reset);
    var taps=0;
    await tester.pumpWidget(MaterialApp(
      theme:ThemeData(extensions:[const WorkspaceStyle(neumorphic:true)]),
      home:Scaffold(body:Padding(padding:const EdgeInsets.all(12),child:VetActionGrid(children:[
        OutlinedButton(onPressed:()=>taps++,child:const Text('Ingreso / retiro / gasto')),
        const OutlinedButton(onPressed:null,child:Text('Exportar respaldo protegido')),
      ]))),
    ));
    await tester.tap(find.text('Ingreso / retiro / gasto'));
    expect(taps,1);
    expect(tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton,'Exportar respaldo protegido')).onPressed,isNull);
    expect(tester.takeException(),isNull);
  });
  testWidgets('planning denied does not render fabricated tasks or management', (tester) async {
    final repo=DeniedPlanner();
    await tester.pumpWidget(MaterialApp(home:ProductivityScreen(repository:repo,member:planning.member)));
    await tester.pumpAndSettle();
    expect(find.textContaining('requiere un plan de clínica con equipo'),findsOneWidget);
    expect(find.text('Preparar semana'),findsNothing);
    expect(find.text('Avance de la semana'),findsNothing);
    expect(repo.writes,isEmpty);
    expect(tester.takeException(),isNull);
  });
  testWidgets('protocol permission denial remains closed', (tester) async {
    final repo=DeniedProtocol();
    await tester.pumpWidget(MaterialApp(home:Scaffold(body:SingleChildScrollView(child:
      ClinicRegisterScreen(repository:repo,member:auth.member,kind:ClinicRegisterKind.protocol,isCurrent:()=>true)))));
    await tester.pumpAndSettle();
    expect(find.textContaining('protocol.read'),findsOneWidget);
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton,'Exportar historial CSV')).onPressed,isNull);
    expect(repo.calls,isEmpty);
    expect(tester.takeException(),isNull);
  });
}
