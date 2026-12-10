import 'dart:async';
import 'package:vetdosis_pro/modules/auth/domain/clinic_membership.dart';
import 'package:vetdosis_pro/modules/hospital/data/hospital_draft_store.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_draft_store.dart';

const owner = ClinicMembership(
  userId: 'user-a',
  clinicId: 'a',
  clinicName: 'Clínica sintética',
  role: ClinicRole.admin,
);
final clock = DateTime(2026, 12, 11, 8);
Map<String, Object?> careSnapshot() => {
  'food': 'Alimento sintético',
  'portion': '5',
  'unit': 'g',
  'device': '',
  'instructions': 'Entrada sintética, sin uso clínico',
  'delay': '10',
  'procedure': 'care-type',
  'minutes': [600],
  'dates': {
    'start': DateTime(2026, 12, 12).toIso8601String(),
    'end': DateTime(2026, 12, 12).toIso8601String(),
  },
  'operation': 'original-operation',
  'attempted': false,
};

class ControlledHospitalStore extends HospitalDraftStore {
  ControlledHospitalStore(ClinicalDraftStore store) : super(store, owner);
  Completer<void>? gate;
  Completer<void>? readGate;
  final trace = <String>[];
  bool failSave = false, failRemove = false;
  @override
  Future<void> save(
    String patientId,
    String stayId,
    String type,
    Map<String, Object?> data,
  ) async {
    trace.add('start:${data['version'] ?? data['confirmed'] ?? 'draft'}');
    await gate?.future;
    if (failSave) throw StateError('Synthetic write failure');
    await super.save(patientId, stayId, type, data);
    trace.add('saved:${data['version'] ?? data['confirmed'] ?? 'draft'}');
  }

  @override
  Future<Map<String, Object?>?> load(
    String patientId,
    String stayId,
    String type,
  ) async {
    await readGate?.future;
    return super.load(patientId, stayId, type);
  }

  @override
  Future<void> remove(String patientId, String stayId, String type) async {
    trace.add('remove');
    if (failRemove) throw StateError('Synthetic cleanup failure');
    await super.remove(patientId, stayId, type);
  }
}
