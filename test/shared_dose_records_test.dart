import 'package:vetdosis_pro/modules/doses/domain/dose_species.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vetdosis_pro/modules/doses/data/local_dose_record_store.dart';
import 'package:vetdosis_pro/modules/doses/data/supabase_dose_record_store.dart';
import 'package:vetdosis_pro/modules/doses/domain/dose_record.dart';
import 'package:vetdosis_pro/modules/doses/domain/pauta_farmacologica.dart';
import 'package:vetdosis_pro/modules/doses/presentation/farmacologico_dose_screen.dart';
import 'package:vetdosis_pro/modules/doses/presentation/patient_dose_calculations_screen.dart';
import 'patients_visual_test.dart' show demoDog;

const source = <String, dynamic>{
  'id': 'P',
  'id_farmaco': 'F',
  'especies': ['Perro'],
  'especie': 'Perro',
  'indicacion': 'Solo prueba sintética',
  'dosis_original': '2,5–5',
  'unidad_original': 'mg/kg',
  'dosis_min': '2.5',
  'dosis_max': '5',
  'base_calculo': 'masa',
  'autor': 'Fuente sintética',
};
Map<String, dynamic> savedRow() => {
  'id': 'server-id',
  'clinic_id': 'a',
  'patient_id': 'dog',
  'created_by': 'author',
  'created_by_label': 'Profesional sintético',
  'created_at': '2026-11-28T12:00:00Z',
  'catalog_version': 'test-v1',
  'source_snapshot': source,
  'principio': 'Referencia sintética',
  'especie': 'Perro',
  'peso_kg': '5',
  'concentracion_mg_ml': '10',
};
DoseRecord record() => DoseRecord(
  id: 'a' * 48,
  createdAt: DateTime.utc(2026, 11, 28),
  principio: 'Referencia sintética',
  dosisLiteral: '2,5–5 mg/kg',
  cita: 'Fuente sintética',
  pesoKg: '5',
  resultadoMg: '12,5–25 mg',
  clinicId: 'a',
  patientId: 'dog',
  pautaId: 'P',
  especie: 'Perro',
  catalogVersion: 'test-v1',
  sourceSnapshot: source,
  concentracionMgMl: '10',
);

class SharedProbe implements SharedDoseRecordStore {
  bool failRead = false, failSave = false;
  final attempts = <DoseRecord>[];
  @override
  Future<DoseWorkspace> workspace(String patientId, {int limit = 50}) async {
    if (failRead) throw StateError('revoked');
    return DoseWorkspace(
      canRecord: true,
      records: [doseRecordFromRow(savedRow())],
    );
  }

  @override
  Future<DoseRecord> save(DoseRecord r) async {
    attempts.add(r);
    if (failSave) throw StateError('network');
    return r.marcarSincronizado(DateTime.utc(2026, 11, 28));
  }

  @override
  Future<List<DoseRecord>> forPatient(String id, {int limit = 50}) async =>
      (await workspace(id)).records;
  @override
  Future<List<DoseRecord>> recent({int limit = 50}) async => [];
}

void main() {
  test('species aliases do not map an unknown patient to another species', () {
    expect(doseSpeciesKey('Caninos'), doseSpeciesKey('Perro'));
    expect(doseSpeciesKey('Felino'), doseSpeciesKey('Gato'));
    expect(doseSpeciesKey('Equino'), doseSpeciesKey('Caballo'));
    expect(doseSpeciesKey('Axolote'), isNot(doseSpeciesKey('Perro')));
  });
  test(
    'server adapter sends source and inputs, not a client-authored result or author',
    () async {
      Map<String, dynamic>? sent;
      final client = SupabaseClient(
        'https://example.test',
        'public-test',
        httpClient: MockClient((req) async {
          sent = jsonDecode(req.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode(savedRow()),
            200,
            request: req,
            headers: {'content-type': 'application/json'},
          );
        }),
      );
      addTearDown(client.dispose);
      final result = await SupabaseDoseRecordStore(
        client,
        clinicId: 'a',
      ).save(record());
      expect(sent!['p_operation_id'], 'a' * 48);
      final payload = sent!['p_calculation'] as Map;
      expect(payload['source_snapshot'], source);
      expect(payload.containsKey('resultado_mg'), false);
      expect(payload.containsKey('created_by'), false);
      expect(result.resultadoMg, '12,5–25 mg');
      expect(result.resultadoMl, '1,25–2,5 mL');
      expect(result.actorLabel, 'Profesional sintético');
      expect(result.id, 'server-id');
      expect(result.syncedAt, isNotNull);
    },
  );
  test(
    'history rejects another patient or clinic instead of returning mixed records',
    () async {
      final client = SupabaseClient(
        'https://example.test',
        'public-test',
        httpClient: MockClient(
          (req) async => http.Response(
            jsonEncode({
              'schema_version': 1,
              'clinic_id': 'a',
              'patient_id': 'dog',
              'can_record': true,
              'records': [
                {...savedRow(), 'patient_id': 'other'},
              ],
            }),
            200,
            request: req,
            headers: {'content-type': 'application/json'},
          ),
        ),
      );
      addTearDown(client.dispose);
      await expectLater(
        SupabaseDoseRecordStore(client, clinicId: 'a').workspace('dog'),
        throwsFormatException,
      );
    },
  );
  test('RPC failure never marks a calculation as shared', () async {
    final client = SupabaseClient(
      'https://example.test',
      'public-test',
      httpClient: MockClient(
        (req) async => http.Response(
          '{"message":"explicit_permission_required","code":"42501"}',
          403,
          request: req,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    addTearDown(client.dispose);
    await expectLater(
      SupabaseDoseRecordStore(client, clinicId: 'a').save(record()),
      throwsA(isA<PostgrestException>()),
    );
    expect(record().syncedAt, isNull);
  });
  testWidgets(
    'save retry keeps the operation and successful save prevents a second submission',
    (tester) async {
      final store = SharedProbe()..failSave = true;
      final book = FarmacologicoCatalog.parse(
        jsonEncode({
          'schema_version': 1,
          'version': 'test-v1',
          'farmacos': [
            {'id': 'F', 'principio_activo': 'Referencia sintética'},
          ],
          'dosis': [source],
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FarmacologicoDoseScreen(
              catalog: book,
              records: store,
              patientSpecies: 'Canino',
              patient: (
                clinicId: 'a',
                patientId: 'dog',
                patientName: 'Paciente sintético',
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Perro').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Referencia sintética'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Solo prueba sintética'));
      await tester.pumpAndSettle();
      final weight = find.widgetWithText(TextField, 'Peso en kg');
      await tester.scrollUntilVisible(
        weight,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.enterText(weight, '5');
      await tester.pumpAndSettle();
      final save = find.byType(CalculatorSaveButton);
      await tester.scrollUntilVisible(
        save,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(store.attempts.length, 1);
      expect(find.textContaining('No se confirmó el guardado'), findsOneWidget);
      store.failSave = false;
      await tester.scrollUntilVisible(
        save,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(store.attempts.length, 2);
      expect(store.attempts[0].id, store.attempts[1].id);
      expect(store.attempts[1].sourceSnapshot, source);
      expect(store.attempts[1].patientId, 'dog');
      expect(tester.widget<CalculatorSaveButton>(save).enabled, false);
      expect(
        find.textContaining('Guardado en el expediente compartido'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'history clears on background and does not restore data after revocation',
    (tester) async {
      final store = SharedProbe();
      await tester.pumpWidget(
        MaterialApp(
          home: PatientDoseCalculationsScreen(
            patient: demoDog,
            clinicId: 'a',
            actorId: 'author',
            store: store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Referencia sintética'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.text('Referencia sintética'), findsNothing);
      store.failRead = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Referencia sintética'), findsNothing);
      expect(find.text('Nuevo cálculo'), findsNothing);
      expect(find.textContaining('No se pudo consultar'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
