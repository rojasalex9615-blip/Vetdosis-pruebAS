import 'package:vetdosis_pro/core/widgets/app_heading_scope.dart';
import 'package:vetdosis_pro/modules/exotics/presentation/exotics_dashboard.dart';
import 'package:vetdosis_pro/modules/clinic_registers/clinic_register_repository.dart';
import 'package:vetdosis_pro/modules/clinic_registers/clinic_register_screen.dart';
import 'clinic_register_screen_test.dart' show RegisterFake;
import 'support/fake_auth.dart' show member;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget screen(bool exotic) {
  final title = exotic ? 'Dashboard Exóticos' : 'Protocolos de la clínica';
  return Scaffold(
    appBar: AppBar(title: Text(title)),
    body: AppHeadingScope(
      screen: title,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: exotic
            ? const ExoticsDashboard()
            : ClinicRegisterScreen(
                repository: RegisterFake()
                  ..canWrite = false
                  ..records = [
                    {
                      'id': 'demo',
                      'recorded_at': '2026-12-24',
                      'data': {
                        'title': 'Ficha documental DEMO',
                        'status': 'draft',
                      },
                    },
                  ],
                member: member,
                kind: ClinicRegisterKind.protocol,
                isCurrent: () => true,
              ),
      ),
    ),
  );
}

void main() {
  testWidgets('Filtros y títulos a 320 dp', (t) async {
    await t.binding.setSurfaceSize(const Size(320, 720));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(home: screen(true)));
    await t.pumpAndSettle();
    expect(find.textContaining('Fauna Exótica'), findsNothing);
    expect(find.textContaining('microclimas, comportamiento'), findsOneWidget);
    final last = find.text('Fauna silvestre');
    await t.ensureVisible(last);
    await t.pumpAndSettle();
    await t.tap(last);
    await t.pumpAndSettle();
    expect(
      t
          .widget<ChoiceChip>(
            find.widgetWithText(ChoiceChip, 'Fauna silvestre'),
          )
          .selected,
      isTrue,
    );
    await t.pumpWidget(MaterialApp(home: screen(false)));
    await t.pumpAndSettle();
    expect(find.text('Protocolos de la clínica'), findsOneWidget);
    expect(find.textContaining('Borrador ·'), findsOneWidget);
    expect(find.text('Exportar historial CSV'), findsOneWidget);
  });
}
