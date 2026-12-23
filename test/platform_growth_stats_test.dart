import 'dart:async';
import 'package:vetdosis_pro/modules/beta/domain/beta_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/beta/presentation/platform_beta_screen.dart';
import 'package:vetdosis_pro/modules/beta/presentation/platform_growth_panel.dart';
import 'beta_boundary_test.dart' show BetaFake;

class GrowthFake extends BetaFake implements PlatformGrowthRepository {
  int reads = 0;
  int growthReads = 0;
  Completer<Map<String, dynamic>>? pendingGrowth;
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
    return {};
  }

  @override
  Future<Map<String, dynamic>> platformGrowth() async {
    growthReads++;
    if (pendingGrowth != null) return pendingGrowth!.future;
    if (growth == null) throw StateError('Unavailable');
    return growth!;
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
    expect(repository.growthReads, 0);
    expect(find.text('Estadísticas de crecimiento'), findsNothing);
  });

  testWidgets('Admin refresh completes while optional metrics remain pending', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 1800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = GrowthFake()
      ..pendingGrowth = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(screen(repository));
    await tester.pumpAndSettle();
    expect(repository.reads, 1);
    expect(repository.growthReads, 1);
    await tester.tap(find.byTooltip('Actualizar estadísticas'));
    await tester.pumpAndSettle();
    expect(repository.reads, 2);
    expect(repository.growthReads, 2);
    expect(
      tester.widget<IconButton>(find.byWidgetPredicate(
        (widget) => widget is IconButton &&
            widget.tooltip == 'Actualizar estadísticas',
      )).onPressed,
      isNotNull,
    );
    final pending = repository.pendingGrowth!;
    repository.pendingGrowth = null;
    pending.complete(repository.growth!);
    await tester.pumpAndSettle();
    expect(metric(tester, 'registered').data, '4');
  });

  testWidgets('Late metric response after MFA loss is discarded', (
    tester,
  ) async {
    final old = GrowthFake()..pendingGrowth = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(screen(old));
    await tester.pumpAndSettle();
    await tester.pumpWidget(screen(old, mfaReady: false));
    old.pendingGrowth!.complete(old.growth!);
    await tester.pumpAndSettle();
    expect(find.text('Estadísticas de crecimiento'), findsNothing);
    final next = GrowthFake()..growth = {'registered': 9};
    await tester.pumpWidget(screen(next));
    await tester.pumpAndSettle();
    expect(metric(tester, 'registered').data, '9');
  });

  testWidgets('Old repository metrics cannot replace new repository metrics', (
    tester,
  ) async {
    final old = GrowthFake()..pendingGrowth = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(screen(old));
    await tester.pumpAndSettle();
    final next = GrowthFake()..growth = {'registered': 9};
    await tester.pumpWidget(screen(next));
    await tester.pumpAndSettle();
    old.pendingGrowth!.complete(old.growth!);
    await tester.pumpAndSettle();
    expect(metric(tester, 'registered').data, '9');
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
