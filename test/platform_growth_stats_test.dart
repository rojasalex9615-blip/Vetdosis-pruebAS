import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/beta/presentation/platform_beta_screen.dart';
import 'package:vetdosis_pro/modules/beta/presentation/platform_growth_panel.dart';
import 'beta_boundary_test.dart' show BetaFake;

class GrowthFake extends BetaFake {
  int reads = 0;
  Map<String, dynamic>? growth = {
    'registered': 4,
    'confirmed': 4,
    'new_7d': 0,
    'last_login_24h': 1,
    'last_login_7d': 1,
    'last_login_30d': 1,
    'linked_users_7d': 1,
    'registrations_by_day': [
      for (var day = 15; day <= 21; day++)
        {'day': '2026-12-$day', 'registrations': 0},
    ],
  };

  @override
  Future<Map<String, dynamic>> administration() async {
    reads++;
    return {'growth': growth};
  }
}

void main() {
  Widget screen(GrowthFake repository, {bool mfaReady = true}) => MaterialApp(
    home: PlatformBetaScreen(
      repository: repository,
      mfaReady: mfaReady,
      onSignOut: () async {},
      onVerified: () async {},
    ),
  );

  Text metric(WidgetTester tester, String key) =>
      tester.widget<Text>(find.byKey(ValueKey('growth-$key')));

  testWidgets('Growth indicators show aggregate values after MFA', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = GrowthFake();
    await tester.pumpWidget(screen(repository));
    await tester.pumpAndSettle();
    expect(repository.reads, 1);
    expect(find.text('Estadísticas de crecimiento'), findsOneWidget);
    expect(find.text('Cuentas registradas'), findsOneWidget);
    expect(metric(tester, 'registered').data, '4');
    expect(metric(tester, 'confirmed').data, '4');
    expect(metric(tester, 'new_7d').data, '0');
    expect(find.text('Registros diarios'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNWidgets(10));
    expect(find.text('Métricas de uso'), findsOneWidget);
  });

  testWidgets('Unavailable metrics are not zeros', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = GrowthFake()..growth = null;
    await tester.pumpWidget(screen(repository));
    await tester.pumpAndSettle();
    expect(
      find.text('Estadísticas no disponibles. No significa cero actividad.'),
      findsOneWidget,
    );
    expect(find.text('0'), findsNothing);
    expect(find.byKey(const ValueKey('growth-registered')), findsNothing);
  });

  testWidgets('No growth data is queried before MFA', (tester) async {
    final repository = GrowthFake();
    await tester.pumpWidget(screen(repository, mfaReady: false));
    await tester.pumpAndSettle();
    expect(repository.reads, 0);
    expect(find.text('Estadísticas de crecimiento'), findsNothing);
  });

  testWidgets('Narrow mobile, absent and malformed counts remain unknown', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: PlatformGrowthPanel(
              growth: {
                'registered': 4,
                'confirmed': -1,
                'new_7d': 0,
                'registrations_by_day': [],
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(metric(tester, 'registered').data, '4');
    expect(metric(tester, 'confirmed').data, '—');
    expect(metric(tester, 'linked_users_7d').data, '—');
    expect(metric(tester, 'new_7d').data, '0');
    expect(find.text('Historial diario no disponible.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
