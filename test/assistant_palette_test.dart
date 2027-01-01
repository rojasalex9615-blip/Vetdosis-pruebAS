import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/ai/domain/local_action.dart';
import 'package:vetdosis_pro/modules/ai/presentation/assistant_host.dart';
import 'package:vetdosis_pro/modules/ai/presentation/local_tools.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('Assistant bubble and local menu · $brightness', (t) async {
      SharedPreferences.setMockInitialValues({
        'assistant.ui.v1.test': '{"integrated":true}',
      });
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 720);
      addTearDown(t.view.reset);
      for (var index = 0; index < paletteNames.length; index++) {
        final model = CoreViewModel(
          SettingsRepository(),
          AppSettings(palette: index),
        );
        addTearDown(model.dispose);
        LocalTarget? chosen;
        await t.pumpWidget(
          MaterialApp(
            key: ValueKey(index),
            theme: VetDosisApp(model: model).theme(brightness),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(1.35),
                highContrast: index == 4,
              ),
              child: child!,
            ),
            home: AssistantHost(
              scope: 'test',
              module: 'Pacientes',
              openMain: () {},
              chat: LocalToolMenu(
                tools: LocalTools(LocalTarget.values.toSet(), (
                  _,
                  action,
                ) async {
                  chosen = action.target;
                }),
              ),
              child: const Scaffold(
                body: AssistantStage(child: SizedBox.expand()),
              ),
            ),
          ),
        );
        await t.pumpAndSettle();
        final bubble = find.byKey(const ValueKey('assistant-bubble'));
        expect(t.getSize(bubble), const Size.square(52));
        await t.tap(bubble);
        await t.pumpAndSettle();
        await t.tap(find.text('Acciones locales'));
        await t.pumpAndSettle();
        final target = find.text('Elegir calculadora');
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
        expect(chosen, LocalTarget.calculations);
        await t.tap(find.byTooltip('Minimizar chat'));
        await t.pumpAndSettle();
        expect(bubble, findsOneWidget);
        expect(t.takeException(), isNull);
      }
    });
  }
}
