import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/beta/presentation/platform_beta_screen.dart';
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

  testWidgets('Growth indicators show aggregate values after MFA', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = GrowthFake();
    await tester.pumpWidget(screen(repository));
    await tester.pumpAndSettle();
    expect(repository.reads, 1);
    expect(find.text('Estadísticas de crecimiento'), findsOneWidget);
    expect(find.text('Cuentas registradas'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('4'), findsNWidgets(2));
  });

  testWidgets('Unavailable metrics are not zeros', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = GrowthFake()..growth = null;
    await tester.pumpWidget(screen(repository));
    await tester.pumpAndSettle();
    expect(find.text('Estadísticas no disponibles. No significa cero actividad.'),
        findsOneWidget);
    expect(find.text('0'), findsNothing);
  });

  testWidgets('No growth data is queried before MFA', (tester) async {
    final repository = GrowthFake();
    await tester.pumpWidget(screen(repository, mfaReady: false));
    await tester.pumpAndSettle();
    expect(repository.reads, 0);
    expect(find.text('Estadísticas de crecimiento'), findsNothing);
  });
}
