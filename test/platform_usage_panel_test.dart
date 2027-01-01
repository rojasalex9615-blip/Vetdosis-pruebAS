import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/beta/domain/beta_repository.dart';
import 'package:vetdosis_pro/modules/beta/presentation/platform_beta_screen.dart';
import 'package:vetdosis_pro/modules/beta/presentation/platform_usage_panel.dart';
import 'beta_boundary_test.dart' show BetaFake;

const syntheticUsage = <String,dynamic>{
  'available':true,'days':30,'timezone':'UTC',
  'counts':[
    {'class':'external','consented_accounts':4,'active_1d':1,'active_7d':2,
      'active_30d':3,'sessions_observed':5,'native_first_observed':1,
      'web_first_observed':2,'module_accounts':[{'module':'catalog','accounts':2},{'module':'feature_dictation_text','accounts':1},{'module':'feature_calculation_result','accounts':1},{'module':'feature_calculation_blocked','accounts':2},{'module':'feature_ai_send_done','accounts':1},{'module':'feature_local_tool_open','accounts':1},{'module':'feature_local_record_saved','accounts':1},{'module':'arbitrary_private_string','accounts':1}]},
    {'class':'test','consented_accounts':1,'active_1d':1,'active_7d':1,
      'active_30d':1,'sessions_observed':1,'native_first_observed':0,
      'web_first_observed':1,'module_accounts':[]},
  ],
  'retention':[
    {'class':'external','day_offset':1,'mature_accounts':2,'returned_accounts':1},
    {'class':'external','day_offset':7,'mature_accounts':1,'returned_accounts':1},
    {'class':'external','day_offset':30,'mature_accounts':0,'returned_accounts':0},
  ],
};

class UsageFake extends BetaFake implements PlatformLifecycleRepository {
  final pending = Completer<Map<String,dynamic>>();
  int reads = 0;
  @override
  Future<Map<String,dynamic>> platformLifecycle() {
    reads++;
    return pending.future;
  }
}

void main() {
  testWidgets('external counts, maturity and verified-installation caveat',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(360,1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child:PlatformUsagePanel(data:syntheticUsage),
    ))));
    await tester.pumpAndSettle();
    expect(find.textContaining('No incluye pruebas'),findsOneWidget);
    expect(find.text('D1 · 1/2 (50%)'),findsOneWidget);
    expect(find.text('D30 · Sin cohorte madura'),findsOneWidget);
    expect(find.text('Vademécum'),findsOneWidget);
    expect(find.text('Dictado con texto recibido'),findsOneWidget);
    expect(find.text('Cálculo con resultado local'),findsOneWidget);
    expect(find.text('Cálculo bloqueado o no válido'),findsOneWidget);
    expect(find.text('Envío del asistente completado'),findsOneWidget);
    expect(find.text('Herramienta local abierta (asistente o ayuda)'),findsOneWidget);
    expect(find.text('Alta local guardada (asistente o ayuda)'),findsOneWidget);
    expect(find.text('Funciones observadas · cuentas distintas'),findsOneWidget);
    expect(find.text('arbitrary_private_string'),findsNothing);
    expect(find.textContaining('no son instalaciones verificadas'),findsOneWidget);
    expect(tester.takeException(),isNull);
  });
  testWidgets('optional telemetry does not block admin and loses data with MFA',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800,2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = UsageFake();
    Widget app(bool mfa) => MaterialApp(home: PlatformBetaScreen(
      repository:repository,mfaReady:mfa,onSignOut:() async {},onVerified:() async {},
    ));
    await tester.pumpWidget(app(false));
    await tester.pumpAndSettle();
    expect(repository.reads,0);
    await tester.pumpWidget(app(true));
    await tester.pumpAndSettle();
    expect(repository.reads,1);
    expect(find.text('Medición pendiente'),findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton,'Aprobar correo')).onPressed,isNotNull);
    await tester.pumpWidget(app(false));
    repository.pending.complete(syntheticUsage);
    await tester.pumpAndSettle();
    expect(find.byType(PlatformUsagePanel),findsNothing);
    expect(find.text('Aprobar correo'),findsNothing);
  });
}
