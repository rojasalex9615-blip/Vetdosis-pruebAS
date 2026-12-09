import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vetdosis_pro/core/app.dart';
import 'package:vetdosis_pro/modules/auth/presentation/auth_view_model.dart';
import 'package:vetdosis_pro/modules/core/data/settings_repository.dart';
import 'package:vetdosis_pro/modules/core/presentation/core_view_model.dart';
import 'package:vetdosis_pro/modules/inventory/domain/inventory_repository.dart';
import 'package:vetdosis_pro/modules/operations/domain/operations_repository.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_models.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_repository.dart';

import 'support/fake_auth.dart' as auth_fixture;

class _Patients implements PatientRepository {
  final patient = const VetPatient(
    id: 'p1',
    clinicId: 'a',
    name: 'Luna',
    species: 'Canino',
    breed: 'Labrador',
    sex: 'Hembra',
    ownerId: 'o1',
  );

  @override
  Future<List<VetPatient>> patients(String clinicId) async => [patient];

  @override
  Future<List<VetOwner>> owners(String clinicId) async => const [
    VetOwner('o1', 'Ana Pérez', '5551234567', '', ''),
  ];

  @override
  Future<List<PatientEvent>> events(String clinicId, String patientId) async =>
      [];

  @override
  Future<String> createPatient(
    String clinicId,
    Map<String, dynamic> patient,
    Map<String, dynamic>? owner,
    String operationId,
  ) async => 'created';

  @override
  Future<void> addEvent(
    String clinicId,
    String patientId,
    EventKind kind,
    Map<String, dynamic> payload,
    String operationId,
  ) async {}
}

class _Operations implements OperationsRepository {
  @override
  Future<Map<String, dynamic>> dashboard(String clinic) async => {
    'appointments': [
      {
        'patient_name': 'Luna',
        'owner_name': 'Ana Pérez',
        'starts_at': '2026-12-06T10:00:00Z',
        'kind': 'Consulta',
      },
    ],
  };

  @override
  Future<void> write(
    String clinic,
    String action,
    Map<String, dynamic> data,
    String operation,
  ) async {}

  @override
  Future<List<Map<String, dynamic>>> medical(
    String clinic, {
    Map<String, dynamic>? details,
    bool consent = false,
  }) async => [];
}

class _Inventory implements InventoryRepository {
  @override
  Future<dynamic> read(String command, Map<String, dynamic> args) async => {
    'products': [
      {
        'nombre': 'Lunavit',
        'available_stock': 3,
        'stock_unit': 'frascos',
        'codigo_barras': '7501234567890',
        'active': true,
      },
    ],
    'shifts': [],
  };

  @override
  Future<dynamic> write(String command, Map<String, dynamic> args) async {}

  @override
  Future<void> photo(
    String clinic,
    String product,
    int version,
    Uint8List bytes,
    String extension,
  ) async {}

  @override
  Future<String> photoUrl(String path) async => '';
}

void main() {
  testWidgets('el buscador está en la barra solo con sesión', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repository = auth_fixture.FakeAuth();
    final auth = AuthViewModel(repository);
    await auth.start();
    final model = CoreViewModel(SettingsRepository(), const AppSettings());
    await tester.pumpWidget(
      MaterialApp(
        home: CoreShell(
          model: model,
          auth: auth,
          patients: _Patients(),
          operations: _Operations(),
          inventory: _Inventory(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('Buscar en la clínica'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(home: CoreShell(model: model)));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Buscar en la clínica'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    model.dispose();
    auth.dispose();
    await repository.controller.close();
  });

  testWidgets('buscar un paciente lo abre en su expediente', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final repository = auth_fixture.FakeAuth();
    final auth = AuthViewModel(repository);
    await auth.start();
    final model = CoreViewModel(SettingsRepository(), const AppSettings());
    await tester.pumpWidget(
      MaterialApp(
        home: CoreShell(
          model: model,
          auth: auth,
          patients: _Patients(),
          operations: _Operations(),
          inventory: _Inventory(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Buscar en la clínica'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('universal-search-field')),
      'luna',
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Pacientes · 1'), findsOneWidget);
    expect(find.text('Agenda · 1'), findsOneWidget);
    expect(find.text('Lunavit'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('search-hit:patients:p1:Luna')));
    await tester.pumpAndSettle();
    expect(model.screen, 'Pacientes');
    expect(model.activityPatientId, 'p1');

    await tester.pumpWidget(const SizedBox());
    model.dispose();
    auth.dispose();
    await repository.controller.close();
  });
}
