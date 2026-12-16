import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vetdosis_pro/modules/auth/domain/staff_labels.dart';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/exotics/data/supabase_exotic_repository.dart';
import 'package:vetdosis_pro/modules/patients/presentation/patients_screen.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/presentation/farmacologico_dose_screen.dart';
import 'package:vetdosis_pro/modules/hospital/presentation/hospital_screen.dart';
import 'package:vetdosis_pro/vet_ui/vet_theme.dart';
import 'patients_test.dart' as patients;
import 'hospital_test.dart' as hospital;

void main() {
  test(
    'a clinic member without a display name remains assigned without leaking an ID',
    () {
      const members = [
        {'user_id': 'member-private-id'},
      ];
      expect(
        appointmentResponsibleLabel('member-private-id', members, []),
        'Integrante del equipo',
      );
      expect(
        appointmentResponsibleLabel('member-private-id', members, [
          {'user_id': 'member-private-id', 'display_name': 'Nombre QA'},
        ]),
        'Nombre QA',
      );
      // Scoped display names can be returned even when this role cannot list
      // team memberships. Preserve their existing presentation contract.
      expect(
        appointmentResponsibleLabel('named-member', [], [
          {'user_id': 'named-member', 'display_name': 'Nombre visible'},
        ]),
        'Nombre visible',
      );
      expect(appointmentResponsibleLabel(null, members, []), 'Sin asignar');
      expect(
        appointmentResponsibleLabel('outside', members, []),
        'Integrante no disponible',
      );
    },
  );

  test(
    'the exotic repository excludes domestic and unclassified patients before related reads',
    () async {
      final requests = <Uri>[];
      final client = SupabaseClient(
        'https://synthetic.invalid',
        'synthetic',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          requests.add(request.url);
          final rows = request.url.path.endsWith('/vet_patients')
              ? [
                  {'id': 'dog-id', 'name': 'Dog QA', 'species': 'perro'},
                  {'id': 'cat-id', 'name': 'Cat QA', 'species': 'gato'},
                  {'id': 'rabbit-id', 'name': 'Rabbit QA', 'species': 'conejo'},
                  {
                    'id': 'unknown-id',
                    'name': 'Unknown QA',
                    'species': 'sin clasificar',
                  },
                ]
              : [];
          return http.Response(
            jsonEncode(rows),
            200,
            request: request,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final result = await SupabaseExoticRepository(client).load('clinic-qa');
      expect(result.specimens.map((p) => p.id), ['rabbit-id']);
      for (final request in requests.where(
        (r) => r.queryParameters.containsKey('patient_id'),
      )) {
        expect(request.queryParameters['patient_id'], contains('rabbit-id'));
        expect(
          request.queryParameters['patient_id'],
          isNot(contains('dog-id')),
        );
        expect(
          request.queryParameters['patient_id'],
          isNot(contains('cat-id')),
        );
      }
    },
  );

  testWidgets(
    'opening an initial patient places their record first without the full roster',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PatientsScreen(
                repository: patients.FakePatients(),
                member: patients.membership(ClinicRole.mvz),
                initialPatientId: patients.patient.id,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Expediente abierto'), findsOneWidget);
      expect(find.text('Buscar paciente o especie'), findsNothing);
      expect(find.text('Nuevo paciente'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Expediente abierto')).dy,
        lessThan(250),
      );
    },
  );

  testWidgets(
    'the real legacy D178 cannot produce mg from a missing unit in the calculator',
    (tester) async {
      final catalog = (await tester.runAsync(FarmacologicoCatalog.load))!;
      final pauta = catalog.pautas.firstWhere((p) => p.id == 'D178');
      final small = FarmacologicoCatalog(
        version: catalog.version,
        principios: catalog.principios
            .where((p) => p.id == pauta.idFarmaco)
            .toList(),
        pautas: [pauta],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: FarmacologicoDoseScreen(catalog: small)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Especie'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Conejo').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enrofloxacino').last);
      await tester.pumpAndSettle();
      final indication = find.text(
        'Infecciones bacterianas (Pasteurella, etc.)',
      );
      await tester.ensureVisible(indication);
      await tester.tap(indication);
      await tester.pumpAndSettle();
      final weight = find.widgetWithText(TextField, 'Peso en kg');
      await tester.ensureVisible(weight);
      await tester.enterText(weight, '2');
      await tester.pumpAndSettle();
      expect(find.textContaining('Unidad no documentada'), findsOneWidget);
      expect(find.text('Dosis en masa'), findsNothing);
      expect(find.text('10–20 mg'), findsNothing);
      expect(find.text('Concentración del empaque'), findsNothing);
    },
  );

  testWidgets('principio activo sencillo calcula sin pedir concentración', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 1000);
    addTearDown(tester.view.reset);
    final fake = FarmacologicoCatalog(
      version: 'qa',
      principios: [
        PrincipioActivo.read({
          'id': 'qa',
          'principio_activo': 'Activo QA',
        }),
      ],
      pautas: [
        PautaFarmacologica.read({
          'id': 'qa00',
          'id_farmaco': 'qa',
          'especie': 'Perro',
          'especies': ['Perro'],
          'indicacion': 'Indicación sintética',
          'base_calculo': 'masa',
          'dosis_min': 1,
          'unidad_original': 'mg/kg',
          'titulo': 'Fuente QA',
        }),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FarmacologicoDoseScreen(catalog: fake, simple: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Especie'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Perro').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activo QA'));
    await tester.pumpAndSettle();
    final indication = find.text('Indicación sintética');
    await tester.ensureVisible(indication);
    await tester.tap(indication);
    await tester.pumpAndSettle();
    final weight = find.widgetWithText(TextField, 'Peso en kg');
    await tester.ensureVisible(weight);
    await tester.enterText(weight, '2');
    await tester.pumpAndSettle();
    expect(find.text('2 mg'), findsOneWidget);
    expect(find.text('Buscar principio activo'), findsNothing);
    expect(find.text('Concentración en mg/mL'), findsNothing);
    final conversion = find.text('Convertir a mL (opcional)');
    await tester.ensureVisible(conversion);
    await tester.tap(conversion);
    await tester.pumpAndSettle();
    expect(find.text('Concentración en mg/mL'), findsOneWidget);
    final change = find.widgetWithText(TextButton, 'Cambiar');
    await tester.ensureVisible(change);
    await tester.pumpAndSettle();
    await tester.tap(change);
    await tester.pumpAndSettle();
    expect(find.text('Buscar principio activo'), findsOneWidget);
    expect(find.text('Concentración en mg/mL'), findsNothing);
    expect(find.text('2 mg'), findsNothing);
  });

  testWidgets('hospital actions use full width at 320 dp and enlarged text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final alerts = await hospital.alerts(hospital.FakeAlarms(supported: false));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 1100),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              child: HospitalScreen(
                repository: hospital.FakeHospital(),
                patients: patients.FakePatients(),
                member: hospital.member(ClinicRole.admin),
                alerts: alerts,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final first = find.widgetWithText(FilledButton, 'Ingresar paciente');
    final second = find.widgetWithText(OutlinedButton, 'Actualizar hoja');
    expect(tester.getSize(first).width, 320);
    expect(
      tester.getTopLeft(second).dy,
      greaterThan(tester.getBottomLeft(first).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'secondary exotic text meets normal-text contrast on the dark surface',
    (tester) async {
      late Color color;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Builder(
            builder: (context) {
              color = VetColors.mutedOn(context);
              return const SizedBox();
            },
          ),
        ),
      );
      final a = color.computeLuminance(),
          b = VetColors.darkSurface.computeLuminance();
      final ratio = (a > b ? a + .05 : b + .05) / (a > b ? b + .05 : a + .05);
      expect(ratio, greaterThanOrEqualTo(4.5));
    },
  );
}
