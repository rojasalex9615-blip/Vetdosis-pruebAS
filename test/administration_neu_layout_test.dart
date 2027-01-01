import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/core/widgets/decision_dialog.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/operations/domain/booking_calendar.dart';
import 'package:vetdosis_pro/modules/operations/domain/operations_repository.dart';
import 'package:vetdosis_pro/modules/operations/presentation/booking_hours_screen.dart';
import 'package:vetdosis_pro/modules/operations/presentation/promotions_screen.dart';

class _Office extends Fake
    implements
        OperationsRepository,
        MarketingRepository,
        ContactDirectoryRepository,
        AppointmentBookingRepository {
  @override
  Future<List<Map<String, dynamic>>> promotions(String clinic) async => [
    {
      'active': true,
      'kind': 'promoción',
      'title': 'Visita preventiva',
      'message': 'Con cita previa',
      'discount_percent': 10,
    },
  ];
  @override
  Future<List<Map<String, dynamic>>> clients(String clinic) async => [];
}

void main() {
  for (final mode in Brightness.values) {
    testWidgets(
      'Horarios y promociones a 320 dp en $mode conservan las decisiones',
      (t) async {
        t.view.physicalSize = const Size(320, 760);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final core = CoreViewModel(SettingsRepository(), const AppSettings());
        final theme = VetDosisApp(model: core).theme(mode);
        final repo = _Office();
        Future<void> open(Widget child) async {
          await t.pumpWidget(
            MaterialApp(
              theme: theme,
              builder: (context, page) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.5)),
                child: page!,
              ),
              home: child,
            ),
          );
          await t.pumpAndSettle();
        }

        await open(
          BookingHoursScreen(
            repository: repo,
            clinic: 'clinic',
            initial: const {},
          ),
        );
        await t.scrollUntilVisible(
          find.text('Lunes'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Lunes'));
        await t.pumpAndSettle();
        expect(find.text('Apertura: Elegir'), findsOneWidget);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.byType(DecisionDialog), findsOneWidget);
        await t.tap(find.text('Seguir editando'));
        await t.pumpAndSettle();
        expect(find.text('Apertura: Elegir'), findsOneWidget);
        expect(t.takeException(), isNull);

        await open(
          PromotionsScreen(
            repository: repo,
            member: const ClinicMembership(
              clinicId: 'clinic',
              clinicName: 'Demo',
              userId: 'u',
              role: ClinicRole.admin,
            ),
          ),
        );
        await t.scrollUntilVisible(
          find.text('Archivar'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        await t.tap(find.text('Archivar'));
        await t.pumpAndSettle();
        expect(find.byType(DecisionDialog), findsOneWidget);
        await t.tap(find.text('Cancelar'));
        await t.pumpAndSettle();
        expect(find.text('Descuento: 10%'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
  }
}
