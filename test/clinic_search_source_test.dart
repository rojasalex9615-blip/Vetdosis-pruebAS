import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/doses/domain/manufacturer_pauta.dart';
import 'package:vetdosis_pro/modules/inventory/domain/inventory_repository.dart';
import 'package:vetdosis_pro/modules/operations/domain/operations_repository.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_models.dart';
import 'package:vetdosis_pro/modules/patients/domain/patient_repository.dart';
import 'package:vetdosis_pro/modules/search/data/clinic_search_source.dart';
import 'package:vetdosis_pro/modules/search/domain/universal_search.dart';

class _Patients implements PatientRepository {
  @override
  Future<List<VetPatient>> patients(String clinicId) async => const [
    VetPatient(
      id: 'p1',
      clinicId: 'a',
      name: 'Luna',
      species: 'Canino',
      breed: 'Labrador',
      sex: 'Hembra',
      ownerId: 'o1',
    ),
  ];

  @override
  Future<List<VetOwner>> owners(String clinicId) async => const [
    VetOwner('o1', 'Ana Pérez', '5551234567', 'ana@example.com', ''),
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
      {'patient_name': '', 'starts_at': '2026-12-06T11:00:00Z'},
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
      {'nombre': 'Descontinuado', 'active': false},
    ],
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

class _ClinicRecorder {
  final List<String> seen = [];
}

class _RecordingPatients extends _Patients {
  _RecordingPatients(this.recorder);
  final _ClinicRecorder recorder;

  @override
  Future<List<VetPatient>> patients(String clinicId) {
    recorder.seen.add('patients:$clinicId');
    return super.patients(clinicId);
  }

  @override
  Future<List<VetOwner>> owners(String clinicId) {
    recorder.seen.add('owners:$clinicId');
    return super.owners(clinicId);
  }
}

class _RecordingOperations extends _Operations {
  _RecordingOperations(this.recorder);
  final _ClinicRecorder recorder;

  @override
  Future<Map<String, dynamic>> dashboard(String clinic) {
    recorder.seen.add('appointments:$clinic');
    return super.dashboard(clinic);
  }
}

class _RecordingInventory extends _Inventory {
  _RecordingInventory(this.recorder);
  final _ClinicRecorder recorder;

  @override
  Future<dynamic> read(String command, Map<String, dynamic> args) {
    recorder.seen.add('inventory:${args['p_clinic']}');
    return super.read(command, args);
  }
}

Future<List<SearchHit>> load(
  SearchScope scope, {
  bool Function(String page)? allowed,
}) => clinicSearchHits(
  scope,
  clinic: 'a',
  patients: _Patients(),
  operations: _Operations(),
  inventory: _Inventory(),
  allowed: allowed ?? (_) => true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('el paciente lleva su tutor y su expediente, no datos clínicos', () async {
    final hits = await load(SearchScope.patients);
    expect(hits.single.title, 'Luna');
    expect(hits.single.subtitle, contains('Tutor: Ana Pérez'));
    expect(hits.single.patientId, 'p1');
    expect(hits.single.route, 'Pacientes');
    expect(hits.single.keywords, contains('5551234567'));
  });

  test('el tutor se ofrece una vez y abre la lista de pacientes', () async {
    final hits = await load(SearchScope.owners);
    expect(hits.single.title, 'Ana Pérez');
    expect(hits.single.route, 'Pacientes');
  });

  test('la agenda descarta las citas sin paciente', () async {
    final hits = await load(SearchScope.appointments);
    expect(hits.single.title, 'Luna');
    expect(hits.single.subtitle, contains('Consulta'));
  });

  test('el inventario descarta lo dado de baja', () async {
    final hits = await load(SearchScope.inventory);
    expect(hits.single.title, 'Lunavit');
    expect(hits.single.keywords, contains('7501234567890'));
  });

  test('los apartados respetan lo que la cáscara autoriza', () async {
    final hits = await load(
      SearchScope.destinations,
      allowed: (page) => page == 'Pacientes',
    );
    expect(hits.map((hit) => hit.route), ['Pacientes']);
    expect(hits.single.keywords, contains('expediente'));
  });

  test('el vademécum se marca sin validar y no repite el producto', () async {
    final catalog = await ManufacturerPautaCatalog.load();
    final hits = await load(SearchScope.catalog);
    expect(hits, isNotEmpty);
    expect(
      hits.length,
      catalog.pautas.map((pauta) => pauta.productUrl).toSet().length,
    );
    for (final hit in hits) {
      expect(hit.route, 'Vademécum');
      expect(hit.subtitle, contains('sin validar'));
      expect(hit.keywords, contains('sin validar'));
    }
  });

  test('cada apartado consulta la clínica de la sesión, no otra', () async {
    final recorder = _ClinicRecorder();
    Future<List<SearchHit>> scoped(SearchScope scope) => clinicSearchHits(
      scope,
      clinic: 'a',
      patients: _RecordingPatients(recorder),
      operations: _RecordingOperations(recorder),
      inventory: _RecordingInventory(recorder),
      allowed: (_) => true,
    );
    await scoped(SearchScope.patients);
    await scoped(SearchScope.owners);
    await scoped(SearchScope.appointments);
    await scoped(SearchScope.inventory);
    expect(recorder.seen, [
      'owners:a',
      'patients:a',
      'owners:a',
      'appointments:a',
      'inventory:a',
    ]);
  });
}
