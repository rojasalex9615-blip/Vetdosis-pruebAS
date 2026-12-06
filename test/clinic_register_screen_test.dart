import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';
import 'package:sembast/sembast_memory.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';
import 'package:vetdosis_pro/modules/offline/data/android_clinical_cipher.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/clinic_registers/clinic_register_repository.dart';
import 'package:vetdosis_pro/modules/clinic_registers/clinic_register_screen.dart';
import 'support/fake_auth.dart';

class RegisterFake implements ClinicRegisterRepository {
  List<Map<String, dynamic>> records = [];
  bool failFirst = false, canWrite = true, canApprove = true;
  final failures = <Object>[];
  final calls = <(Map<String, String>, String?, String)>[];
  @override
  Future<ClinicRegisterPage> list(
    String clinic,
    ClinicRegisterKind kind,
    int offset,
  ) async => ClinicRegisterPage(records, canWrite, canApprove, false);
  @override
  Future<String> append(
    String clinic,
    ClinicRegisterKind kind,
    Map<String, String> data,
    String? previous,
    String operation,
  ) async {
    calls.add((Map.of(data), previous, operation));
    if (failures.isNotEmpty) throw failures.removeAt(0);
    if (failFirst && calls.length == 1) throw StateError('Network');
    return 'saved';
  }
}

Future<void> fill(WidgetTester tester, String label, String value) async {
  final field = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
}

class RegisterCipher extends AndroidClinicalCipher {
  const RegisterCipher();
  @override
  Future<String> seal(Map<String, Object?> data, List<String> scope) async =>
      jsonEncode({'scope': scope, 'data': data});
  @override
  Future<Map<String, Object?>> open(String envelope, List<String> scope) async {
    final row = jsonDecode(envelope) as Map;
    if (jsonEncode(row['scope']) != jsonEncode(scope)) {
      throw StateError('Scope');
    }
    return Map<String, Object?>.from(row['data'] as Map);
  }
}

void main() {
  for (final uncertainFirst in [false, true]) {
    testWidgets(
      'SQL rejection preserves previous uncertainty: $uncertainFirst',
      (tester) async {
        final repo = RegisterFake();
        if (uncertainFirst) repo.failures.add(StateError('Network'));
        repo.failures.add(
          const PostgrestException(
            message: 'invalid_register_data',
            code: 'P0001',
          ),
        );
        await tester.binding.setSurfaceSize(const Size(900, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ClinicRegisterScreen(
                  repository: repo,
                  member: member,
                  kind: ClinicRegisterKind.rpbi,
                  isCurrent: () => true,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await fill(tester, 'Identificación del lote', 'Synthetic lot');
        await fill(
          tester,
          'Tipo de residuo según el criterio de la clínica',
          'Synthetic type',
        );
        await fill(
          tester,
          'Área de generación o almacenamiento',
          'Synthetic area',
        );
        await tester.ensureVisible(find.text('Guardar registro'));
        await tester.tap(find.text('Guardar registro'));
        await tester.pumpAndSettle();
        if (uncertainFirst) {
          await tester.tap(find.text('Reintentar guardado'));
          await tester.pumpAndSettle();
          expect(find.text('Reintentar guardado'), findsOneWidget);
          await tester.tap(find.text('Reintentar guardado'));
          await tester.pumpAndSettle();
          expect(repo.calls, hasLength(3));
          expect(repo.calls.map((call) => call.$3).toSet(), hasLength(1));
        } else {
          expect(find.text('Reintentar guardado'), findsNothing);
          expect(find.textContaining('El servidor rechazó'), findsOneWidget);
          await fill(tester, 'Identificación del lote', 'Corrected lot');
          await tester.ensureVisible(find.text('Guardar registro'));
          await tester.tap(find.text('Guardar registro'));
          await tester.pumpAndSettle();
          expect(repo.calls, hasLength(2));
          expect(repo.calls.first.$3, isNot(repo.calls.last.$3));
        }
      },
    );
  }

  testWidgets(
    'pending register survives recreation and retries original operation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final database = (await tester.runAsync(
        () => databaseFactoryMemory.openDatabase('register-pending'),
      ))!;
      final store = ClinicalDraftStore(
        database,
        cipher: const RegisterCipher(),
      );
      final repo = RegisterFake()..failFirst = true;
      Widget app() => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ClinicRegisterScreen(
              repository: repo,
              member: member,
              kind: ClinicRegisterKind.rpbi,
              pendingStore: store,
              isCurrent: () => true,
            ),
          ),
        ),
      );
      await tester.pumpWidget(app());
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      await fill(tester, 'Identificación del lote', 'Persistent lot');
      await fill(
        tester,
        'Tipo de residuo según el criterio de la clínica',
        'Synthetic type',
      );
      await fill(
        tester,
        'Área de generación o almacenamiento',
        'Synthetic area',
      );
      await tester.ensureVisible(find.text('Guardar registro'));
      await tester.tap(find.text('Guardar registro'));
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      expect(repo.calls, hasLength(1));
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(app());
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Persistent lot'), findsOneWidget);
      await tester.ensureVisible(find.text('Reintentar guardado'));
      await tester.tap(find.text('Reintentar guardado'));
      await tester.runAsync(
        () async => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await tester.pumpAndSettle();
      expect(repo.calls, hasLength(2));
      expect(repo.calls.first.$3, repo.calls.last.$3);
      expect(repo.calls.first.$1, repo.calls.last.$1);
      expect(
        await tester.runAsync(
          () => store.load([
            member.userId,
            member.clinicId,
            'clinic-register',
            'rpbi',
            'pending',
          ]),
        ),
        isNull,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(database.close);
    },
  );

  testWidgets(
    'RPBI unknown quantity and uncertain retry keep stable operation',
    (tester) async {
      final repo = RegisterFake()..failFirst = true;
      await tester.binding.setSurfaceSize(const Size(900, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ClinicRegisterScreen(
                repository: repo,
                member: member,
                kind: ClinicRegisterKind.rpbi,
                isCurrent: () => true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await fill(tester, 'Identificación del lote', 'Synthetic lot');
      await fill(
        tester,
        'Tipo de residuo según el criterio de la clínica',
        'Synthetic type',
      );
      await fill(
        tester,
        'Área de generación o almacenamiento',
        'Synthetic area',
      );
      await tester.ensureVisible(find.text('Guardar registro'));
      await tester.tap(find.text('Guardar registro'));
      await tester.pumpAndSettle();
      expect(repo.calls, hasLength(1));
      expect(repo.calls.first.$1.containsKey('quantity'), isFalse);
      expect(repo.calls.first.$1['quantity_status'], 'unknown');
      await tester.tap(find.text('Reintentar guardado'));
      await tester.pumpAndSettle();
      expect(repo.calls, hasLength(2));
      expect(repo.calls.first.$3, repo.calls.last.$3);
      expect(find.text('Synthetic lot'), findsNothing);
      expect(find.text('Guardado confirmado.'), findsOneWidget);
      await fill(tester, 'Identificación del lote', 'Next lot');
      await fill(
        tester,
        'Tipo de residuo según el criterio de la clínica',
        'Synthetic type',
      );
      await fill(
        tester,
        'Área de generación o almacenamiento',
        'Synthetic area',
      );
      await tester.ensureVisible(find.text('Guardar registro'));
      await tester.tap(find.text('Guardar registro'));
      await tester.pumpAndSettle();
      expect(repo.calls, hasLength(3));
      expect(repo.calls.last.$3, isNot(repo.calls.first.$3));
    },
  );

  testWidgets(
    'protocol approval submits reviewed exact version with prior identity',
    (tester) async {
      final repo = RegisterFake()
        ..records = [
          {
            'id': 'draft-id',
            'superseded': false,
            'actor_id': 'author',
            'recorded_at': 'UTC',
            'data': {
              'title': 'Synthetic protocol',
              'document_reference': 'Source',
              'version': 'one',
              'applicability': 'Synthetic scope',
              'steps': 'Synthetic steps',
              'status': 'draft',
            },
          },
        ];
      await tester.binding.setSurfaceSize(const Size(900, 1600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ClinicRegisterScreen(
                repository: repo,
                member: member,
                kind: ClinicRegisterKind.protocol,
                isCurrent: () => true,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Synthetic protocol'));
      await tester.tap(find.text('Synthetic protocol'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Revisar y aprobar'));
      await tester.tap(find.text('Revisar y aprobar'));
      await tester.pumpAndSettle();
      await fill(
        tester,
        'Motivo de la nueva versión o cambio de estado',
        'Synthetic review',
      );
      await tester.ensureVisible(find.byType(CheckboxListTile));
      await tester.tap(find.byType(CheckboxListTile));
      await tester.ensureVisible(find.text('Guardar registro'));
      await tester.tap(find.text('Guardar registro'));
      await tester.pumpAndSettle();
      expect(repo.calls, hasLength(1));
      expect(repo.calls.single.$2, 'draft-id');
      expect(repo.calls.single.$1['steps'], 'Synthetic steps');
      expect(repo.calls.single.$1['reviewed'], 'true');
      expect(repo.calls.single.$1['status'], 'approved');
    },
  );

  testWidgets('read-only grant hides register form', (tester) async {
    final repo = RegisterFake()..canWrite = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ClinicRegisterScreen(
              repository: repo,
              member: member,
              kind: ClinicRegisterKind.rpbi,
              isCurrent: () => true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Guardar registro'), findsNothing);
    expect(find.byType(TextFormField), findsNothing);
  });
}
