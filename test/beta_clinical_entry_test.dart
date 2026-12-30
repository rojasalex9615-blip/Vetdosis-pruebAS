import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/widgets/clinical_entry_panel.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_screen.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'support/fake_auth.dart';

void main() {
  for (final emergency in [true, false]) {
    testWidgets('Clinical entry at 320 dp, emergency = $emergency', (t) async {
      await t.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => t.binding.setSurfaceSize(null));
      var selected = false;
      await t.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.3)),
            child: Scaffold(
              body: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: ClinicalEntryPanel(
                  emergency: emergency,
                  onSelect: () => selected = true,
                  onProtocols: null,
                ),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.text('Abrir biblioteca de protocolos'), findsNothing);
      expect(
        find.text(emergency ? 'Transfusión' : 'Evaluación preanestésica'),
        findsOneWidget,
      );
      await t.tap(find.textContaining('Seleccionar caso'));
      expect(selected, isTrue);
    });
  }
  testWidgets(
    'Registration shows the password rule without pre-filling credentials',
    (t) async {
      final auth = AuthViewModel(FakeAuth()..userId = null)
        ..loadingMemberships = false;
      addTearDown(auth.dispose);
      await t.pumpWidget(
        MaterialApp(home: AuthScreen(model: auth, initialRegister: true)),
      );
      await t.pumpAndSettle();
      final password = t
          .widgetList<TextField>(find.byType(TextField))
          .singleWhere((field) => field.obscureText);
      expect(password.decoration?.hintText, 'Mínimo 8 caracteres');
      expect(
        password.decoration?.floatingLabelBehavior,
        FloatingLabelBehavior.always,
      );
      expect(password.controller?.text, isEmpty);
    },
  );
}
