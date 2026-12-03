import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/hospital/domain/hospital_monitoring_ledger.dart';

void main() {
  final observed = DateTime.utc(2026, 12, 3, 10);
  HospitalFluidMovement movement(
    FluidCategory category, {
    HospitalDatumStatus status = HospitalDatumStatus.measured,
    double? volumeMl,
    String patientId = 'patient-1',
    String? methodId,
  }) => HospitalFluidMovement(
    clinicId: 'clinic-1',
    stayId: 'stay-1',
    patientId: patientId,
    observedAt: observed,
    category: category,
    status: status,
    volumeMl: volumeMl,
    collectionMethodId: methodId,
  );

  test('preserves the 20 parameters and nine methods as unvalidated labels', () {
    expect(
      hospitalMonitoringReferences.where(
        (r) => r.type == MonitoringReferenceType.parameter,
      ).length,
      20,
    );
    expect(
      hospitalMonitoringReferences.where(
        (r) => r.type == MonitoringReferenceType.collectionMethod,
      ).length,
      9,
    );
    expect(
      hospitalMonitoringReferences.map((r) => r.id).toSet().length,
      29,
    );
    expect(monitoringReference('T20-07')?.label,
        'Sonda de alimentación: cantidad residual gástrica');
  });

  test('an observation preserves measurement, estimate, absence and method', () {
    final measured = HospitalMonitoringObservation(
      clinicId: 'clinic-1',
      stayId: 'stay-1',
      patientId: 'patient-1',
      observedAt: observed,
      parameterId: 'T19-08',
      status: HospitalDatumStatus.measured,
      value: '2',
      unit: 'mL',
      collectionMethodId: 'T20-01',
    );
    expect(measured.value, '2');
    expect(measured.collectionMethodId, 'T20-01');
    final estimated = HospitalMonitoringObservation(
      clinicId: 'clinic-1',
      stayId: 'stay-1',
      patientId: 'patient-1',
      observedAt: observed,
      parameterId: 'T19-08',
      status: HospitalDatumStatus.estimated,
      value: 'aproximadamente 2',
      methodDescription: 'Estimación del operador',
    );
    expect(estimated.status, HospitalDatumStatus.estimated);
    final absent = HospitalMonitoringObservation(
      clinicId: 'clinic-1',
      stayId: 'stay-1',
      patientId: 'patient-1',
      observedAt: observed,
      parameterId: 'T19-08',
      status: HospitalDatumStatus.absent,
    );
    expect(absent.value, isNull);
    expect(
      () => HospitalMonitoringObservation(
        clinicId: 'clinic-1',
        stayId: 'stay-1',
        patientId: 'patient-1',
        observedAt: observed,
        parameterId: 'T19-08',
        status: HospitalDatumStatus.absent,
        value: '0',
      ),
      throwsFormatException,
    );
  });

  test('rejects swapped T19/T20 identifiers and local timestamps', () {
    expect(
      () => HospitalMonitoringObservation(
        clinicId: 'clinic-1',
        stayId: 'stay-1',
        patientId: 'patient-1',
        observedAt: observed,
        parameterId: 'T20-01',
        status: HospitalDatumStatus.measured,
        value: '1',
      ),
      throwsFormatException,
    );
    expect(
      () => HospitalMonitoringObservation(
        clinicId: 'clinic-1',
        stayId: 'stay-1',
        patientId: 'patient-1',
        observedAt: observed.toLocal(),
        parameterId: 'T19-01',
        status: HospitalDatumStatus.measured,
        value: 'palpable',
      ),
      throwsFormatException,
    );
  });

  test('sums recorded medications, infusion, flush, enteral and outputs', () {
    final summary = HospitalFluidSummary.fromMovements(
      'clinic-1', 'stay-1', 'patient-1', [
        movement(FluidCategory.infusion, volumeMl: 100),
        movement(FluidCategory.medication, volumeMl: 5),
        movement(FluidCategory.flush, volumeMl: 10),
        movement(FluidCategory.enteral, volumeMl: 25),
        movement(FluidCategory.urine, volumeMl: 40, methodId: 'T20-01'),
        movement(FluidCategory.drainage, volumeMl: 15),
        movement(FluidCategory.gastricResidual, volumeMl: 20,
            methodId: 'T20-07'),
      ],
    );
    expect(summary.knownIntakeMl, 140);
    expect(summary.knownOutputMl, 55);
    expect(summary.knownNetMl, 85);
    expect(summary.hasUnknownVolumes, isFalse);
  });

  test('missing volume is unknown, never zero or a complete net', () {
    final summary = HospitalFluidSummary.fromMovements(
      'clinic-1', 'stay-1', 'patient-1', [
        movement(FluidCategory.infusion, volumeMl: 100),
        movement(FluidCategory.urine,
            status: HospitalDatumStatus.absent),
      ],
    );
    expect(summary.knownIntakeMl, 100);
    expect(summary.knownOutputMl, 0);
    expect(summary.unknownCount, 1);
    expect(summary.knownNetMl, isNull);
    expect(
      () => movement(FluidCategory.urine,
          status: HospitalDatumStatus.absent, volumeMl: 0),
      throwsFormatException,
    );
  });

  test('refuses movements from another patient', () {
    expect(
      () => HospitalFluidSummary.fromMovements(
        'clinic-1', 'stay-1', 'patient-1', [
          movement(FluidCategory.infusion,
              volumeMl: 10, patientId: 'patient-2'),
        ],
      ),
      throwsFormatException,
    );
  });

  test('TVI and VTBI are distinct readings, neither inferred', () {
    final reading = HospitalDeviceVolumes(
      clinicId: 'clinic-1',
      stayId: 'stay-1',
      patientId: 'patient-1',
      deviceId: 'pump-1',
      observedAt: observed,
      tviMl: 40,
      vtbiMl: 120,
    );
    expect(reading.tviMl, 40);
    expect(reading.vtbiMl, 120);
    final tviOnly = HospitalDeviceVolumes(
      clinicId: 'clinic-1',
      stayId: 'stay-1',
      patientId: 'patient-1',
      deviceId: 'pump-1',
      observedAt: observed,
      tviMl: 40,
    );
    expect(tviOnly.vtbiMl, isNull);
  });
}
