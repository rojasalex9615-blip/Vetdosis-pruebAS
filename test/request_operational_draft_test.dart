import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/ai/presentation/request_ai_draft.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';

import 'ai_plans_test.dart' show AiFake;

const _member = ClinicMembership(
  clinicId: 'clinic',
  clinicName: 'Clínica sintética',
  userId: 'user-a',
  role: ClinicRole.admin,
);

void main() {
  testWidgets(
    'operational payment draft refuses a repository without the server cycle',
    (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (value) {
              context = value;
              return const SizedBox();
            },
          ),
        ),
      );

      // The guard runs before the draft screen is opened, so a plain chat
      // repository must fail without touching the navigator.
      await expectLater(
        requestOperationalPaymentDraft(
          context,
          repository: AiFake(),
          member: _member,
          title: 'Borrador',
          request: 'Cobro de prueba',
        ),
        throwsFormatException,
      );
    },
  );
}
