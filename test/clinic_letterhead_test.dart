import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/forms/domain/clinic_letterhead.dart';
import 'package:vetdosis_pro/modules/forms/presentation/branding_editor.dart';
import 'forms_test.dart' show FakeForms, schema;

void main() {
  test('Conserva contactos anteriores y separa registro y cédula', () {
    const old = 'Membrete libre\nWhatsApp 555';
    final profile = ClinicLetterhead(old);
    expect(profile.header, old);
    for (final key in ClinicLetterhead.labels) {
      profile.details[key] = 'Valor $key';
    }
    final read = ClinicLetterhead(profile.header);
    expect(read.notes, old);
    expect(read.details, profile.details);
    expect(read.error, isNull);
    read.details.remove('MVZ a cargo de la clínica');
    expect(read.error, isNotNull);
    expect(ClinicLetterhead('a' * 2001).error, isNotNull);
  });
  testWidgets('El perfil recupera los datos y valida antes de generar PDF', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final model = ClinicLetterhead('Contacto anterior')
      ..details['Dirección'] = 'Calle 12';
    await t.pumpWidget(
      MaterialApp(
        home: BrandingEditor(
          repository: FakeForms(),
          clinicId: 'a',
          schema: schema('general'),
          initial: {'header': model.header},
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Calle 12'), findsOneWidget);
    expect(find.text('Contacto anterior'), findsOneWidget);
    await t.enterText(
      find.widgetWithText(TextFormField, 'Cédula del MVZ a cargo'),
      'DEMO',
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Indica el nombre'), findsOneWidget);
    expect(
      t
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Vista previa PDF'),
          )
          .onPressed,
      isNull,
    );
    expect(t.takeException(), isNull);
  });
}
