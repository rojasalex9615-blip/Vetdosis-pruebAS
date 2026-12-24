import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/welcome/presentation/guided_start_screen.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_screen.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/operations/presentation/appointment_calendar.dart';
import 'support/fake_auth.dart';

void main() {
  testWidgets('Guide clips its decorative icon and preserves review plus navigation at 320dp', (t) async {
    t.view.physicalSize = const Size(320, 1100);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    SharedPreferences.setMockInitialValues({});
    final core = CoreViewModel(SettingsRepository(), const AppSettings(visualStyle: 'neu'));
    addTearDown(core.dispose);
    String? route;
    await t.pumpWidget(MaterialApp(
      theme: VetDosisApp(model: core).theme(Brightness.light),
      home: Scaffold(body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: GuidedStartScreen(scope: 'demo', onNavigate: (v) => route = v),
      )),
    ));
    await t.pumpAndSettle();
    final glyph = find.byKey(const ValueKey('guide-masked-icon-0'));
    final title = find.text(guideSteps.first.$1);
    expect(glyph, findsOneWidget);
    expect(find.ancestor(of: glyph, matching: find.byType(ClipRRect)), findsWidgets);
    final cardClip = find.ancestor(of: glyph, matching: find.byType(ClipRRect)).first;
    final glyphRect = t.getRect(glyph);
    final clipRect = t.getRect(cardClip);
    final visible = glyphRect.intersect(clipRect);
    expect(visible.width / glyphRect.width, inInclusiveRange(.65, .80));
    expect(glyphRect.width, inInclusiveRange(90, 170));
    final tools = find.text(guideSteps[2].$1);
    final toolsText = t.widget<Text>(tools);
    final word = TextPainter(text: TextSpan(text: 'herramientas', style: toolsText.style),
      textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(t.element(tools)))..layout();
    expect(t.getSize(tools).width, greaterThanOrEqualTo(word.width),
      reason: 'the complete word herramientas must fit without the checkbox stealing width');
    word.dispose();
    expect(find.text('Revisado'), findsNWidgets(guideSteps.length));
    expect(glyphRect.right, lessThan(t.getRect(title).left));
    await t.tap(find.byType(CheckboxListTile).first);
    await t.pumpAndSettle();
    expect(t.widget<CheckboxListTile>(find.byType(CheckboxListTile).first).value, true);
    await t.ensureVisible(find.text('Abrir').first);
    await t.tap(find.text('Abrir').first);
    await t.pumpAndSettle();
    expect(route, 'Mi cuenta');
    expect(t.takeException(), isNull);
  });

  testWidgets('Account shows actual active workspace and preserves refresh', (t) async {
    SharedPreferences.setMockInitialValues({});
    final repo = FakeAuth();
    final auth = AuthViewModel(repo);
    await auth.start();
    await t.pumpWidget(MaterialApp(home: ClinicAccountScreen(model: auth)));
    await t.pumpAndSettle();
    expect(find.text('Espacio activo'), findsOneWidget);
    expect(find.text(auth.active!.displayName), findsWidgets);
    expect(find.text('${auth.memberships.length} áreas'), findsOneWidget);
    expect(find.byTooltip('Actualizar permisos'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    auth.dispose();
    await repo.controller.close();
  });

  testWidgets('Calendar selected day retains semantics and selection', (t) async {
    var selected = DateTime(2026, 12, 24);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, setState) => AppointmentCalendar(
        appointments: const [], selectedDay: selected,
        today: DateTime(2026, 12, 24),
        firstDate: DateTime(2026, 12, 1), lastDate: DateTime(2027, 1, 31),
        onDateChanged: (v) => setState(() => selected = v),
      ),
    ))));
    final day = find.byKey(const ValueKey('calendar-day-2026-12-25'));
    await t.tap(day);
    await t.pumpAndSettle();
    expect(selected.day, 25);
    expect(t.takeException(), isNull);
  });
}
