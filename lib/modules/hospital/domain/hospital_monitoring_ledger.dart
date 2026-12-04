// Descriptive hospital observations and fluid movements for a selected stay.
//
// The AAHA 2024 tables below are documentary candidates, not validated
// clinical rules. They supply labels only: no units, frequency, thresholds,
// diagnosis, or treatment recommendation is inferred from them.

enum HospitalDatumStatus { measured, estimated, absent }

enum MonitoringReferenceType { parameter, collectionMethod }

class MonitoringReference {
  const MonitoringReference(this.id, this.label, this.type);
  final String id;
  final String label;
  final MonitoringReferenceType type;
}

/// Table 19 (20 parameters) and table 20 (9 collection methods).
/// Source: Davis H et al., JAAHA 2013;49(3):149-159, reproduced in
/// DOI 10.5326/JAAHA-MS-7444, PDF p.29 / journal p.159.
/// Documentary status: visual comparison; technical review pending;
/// clinical validation pending. Intended source scope: dogs and cats.
const hospitalMonitoringReferences = <MonitoringReference>[
  MonitoringReference(
    'T19-01',
    'Frecuencia y calidad del pulso',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-02',
    'Tiempo de llenado capilar',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-03',
    'Color de mucosas',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-04',
    'Frecuencia y esfuerzo respiratorio',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-05',
    'Sonidos pulmonares',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-06',
    'Turgencia cutánea',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-07',
    'Peso corporal',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-08',
    'Producción urinaria',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-09',
    'Estado mental',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-10',
    'Temperatura de extremidades',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-11',
    'Hematocrito/sólidos totales',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-12',
    'Proteína total',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-13',
    'Lactato sérico',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-14',
    'Densidad urinaria',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-15',
    'Nitrógeno ureico sanguíneo',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-16',
    'Creatinina',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-17',
    'Electrolitos',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-18',
    'Presión arterial',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-19',
    'Gases sanguíneos venosos o arteriales',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T19-20',
    'Saturación de oxígeno',
    MonitoringReferenceType.parameter,
  ),
  MonitoringReference(
    'T20-01',
    'Orina: catéter urinario con sistema cerrado',
    MonitoringReferenceType.collectionMethod,
  ),
  MonitoringReference(
    'T20-02',
    'Orina: empapadores absorbentes',
    MonitoringReferenceType.collectionMethod,
  ),
  MonitoringReference(
    'T20-03',
    'Orina: arena no absorbente',
    MonitoringReferenceType.collectionMethod,
  ),
  MonitoringReference(
    'T20-04',
    'Orina: recogida espontánea durante paseos',
    MonitoringReferenceType.collectionMethod,
  ),
  MonitoringReference(
    'T20-05',
    'Estimación de volumen de vómito y diarrea',
    MonitoringReferenceType.collectionMethod,
  ),
  MonitoringReference(
    'T20-06',
    'Sonda de alimentación: cantidad administrada',
    MonitoringReferenceType.collectionMethod,
  ),
  MonitoringReference(
    'T20-07',
    'Sonda de alimentación: cantidad residual gástrica',
    MonitoringReferenceType.collectionMethod,
  ),
  MonitoringReference(
    'T20-08',
    'Peso corporal',
    MonitoringReferenceType.collectionMethod,
  ),
  MonitoringReference(
    'T20-09',
    'Volumen de drenajes',
    MonitoringReferenceType.collectionMethod,
  ),
];

MonitoringReference? monitoringReference(String id) {
  for (final reference in hospitalMonitoringReferences) {
    if (reference.id == id) return reference;
  }
  return null;
}

void _requireIdentity(String clinicId, String stayId, String patientId) {
  if (clinicId.trim().isEmpty ||
      stayId.trim().isEmpty ||
      patientId.trim().isEmpty) {
    throw const FormatException('Clínica, estancia y paciente requeridos.');
  }
}

void _requireTime(DateTime observedAt) {
  if (!observedAt.isUtc) {
    throw const FormatException('La hora observada debe expresarse en UTC.');
  }
}

/// One literal observation. A source label never decides its unit or meaning.
class HospitalMonitoringObservation {
  HospitalMonitoringObservation({
    required this.clinicId,
    required this.stayId,
    required this.patientId,
    required this.observedAt,
    required this.parameterId,
    required this.status,
    this.value,
    this.unit,
    this.collectionMethodId,
    this.methodDescription,
  }) {
    _requireIdentity(clinicId, stayId, patientId);
    _requireTime(observedAt);
    if (monitoringReference(parameterId)?.type !=
        MonitoringReferenceType.parameter) {
      throw const FormatException('Parámetro T19 desconocido.');
    }
    if (collectionMethodId != null &&
        monitoringReference(collectionMethodId!)?.type !=
            MonitoringReferenceType.collectionMethod) {
      throw const FormatException('Método T20 desconocido.');
    }
    if (status == HospitalDatumStatus.absent) {
      if (value != null || unit != null) {
        throw const FormatException('Dato ausente no equivale a cero.');
      }
    } else if (value == null || value!.trim().isEmpty) {
      throw const FormatException('Registra el valor observado o estimado.');
    }
    if (unit != null && unit!.trim().isEmpty) {
      throw const FormatException('La unidad no puede estar vacía.');
    }
    if (methodDescription != null && methodDescription!.trim().isEmpty) {
      throw const FormatException('El método no puede estar vacío.');
    }
  }

  final String clinicId, stayId, patientId, parameterId;
  final DateTime observedAt;
  final HospitalDatumStatus status;
  final String? value, unit, collectionMethodId, methodDescription;
}

enum FluidDirection { intake, output, observation }

/// Categories describe recorded movement, not a prescription or indication.
enum FluidCategory {
  infusion,
  medication,
  flush,
  enteral,
  oral,
  urine,
  vomit,
  diarrhea,
  drainage,
  gastricResidual,
  other,
}

FluidDirection directionForFluidCategory(FluidCategory category) =>
    switch (category) {
      FluidCategory.infusion ||
      FluidCategory.medication ||
      FluidCategory.flush ||
      FluidCategory.enteral ||
      FluidCategory.oral => FluidDirection.intake,
      FluidCategory.urine ||
      FluidCategory.vomit ||
      FluidCategory.diarrhea ||
      FluidCategory.drainage => FluidDirection.output,
      FluidCategory.gastricResidual ||
      FluidCategory.other => FluidDirection.observation,
    };

/// One volume entered by a professional. Unknown volumes remain null.
class HospitalFluidMovement {
  HospitalFluidMovement({
    required this.clinicId,
    required this.stayId,
    required this.patientId,
    required this.observedAt,
    required this.category,
    required this.status,
    this.volumeMl,
    this.collectionMethodId,
    this.methodDescription,
    this.deviceId,
  }) {
    _requireIdentity(clinicId, stayId, patientId);
    _requireTime(observedAt);
    if (status == HospitalDatumStatus.absent) {
      if (volumeMl != null) {
        throw const FormatException('Volumen ausente no equivale a cero.');
      }
    } else if (volumeMl == null || !volumeMl!.isFinite || volumeMl! < 0) {
      throw const FormatException('Volumen no negativo en mL requerido.');
    }
    if (collectionMethodId != null &&
        monitoringReference(collectionMethodId!)?.type !=
            MonitoringReferenceType.collectionMethod) {
      throw const FormatException('Método T20 desconocido.');
    }
    if (methodDescription != null && methodDescription!.trim().isEmpty) {
      throw const FormatException('El método no puede estar vacío.');
    }
    if (deviceId != null && deviceId!.trim().isEmpty) {
      throw const FormatException('Identificador de dispositivo vacío.');
    }
  }

  final String clinicId, stayId, patientId;
  final DateTime observedAt;
  final FluidCategory category;
  final HospitalDatumStatus status;
  final double? volumeMl;
  final String? collectionMethodId, methodDescription, deviceId;
  FluidDirection get direction => directionForFluidCategory(category);
}

/// Device readings preserve total infused (TVI) and volume to be infused
/// (VTBI) independently; neither is silently substituted for the other.
class HospitalDeviceVolumes {
  HospitalDeviceVolumes({
    required this.clinicId,
    required this.stayId,
    required this.patientId,
    required this.deviceId,
    required this.observedAt,
    this.tviMl,
    this.vtbiMl,
  }) {
    _requireIdentity(clinicId, stayId, patientId);
    _requireTime(observedAt);
    if (deviceId.trim().isEmpty || (tviMl == null && vtbiMl == null)) {
      throw const FormatException(
        'Dispositivo y lectura TVI o VTBI requeridos.',
      );
    }
    for (final value in [tviMl, vtbiMl]) {
      if (value != null && (!value.isFinite || value < 0)) {
        throw const FormatException('Lectura de dispositivo inválida.');
      }
    }
  }

  final String clinicId, stayId, patientId, deviceId;
  final DateTime observedAt;
  final double? tviMl, vtbiMl;
}

/// Arithmetic over explicitly entered mL only. Residual gastric and other
/// observations do not become losses. Incomplete data never yields a net.
class HospitalFluidSummary {
  HospitalFluidSummary._(
    this.knownIntakeMl,
    this.knownOutputMl,
    this.unknownCount,
  );

  factory HospitalFluidSummary.fromMovements(
    String clinicId,
    String stayId,
    String patientId,
    Iterable<HospitalFluidMovement> movements,
  ) {
    _requireIdentity(clinicId, stayId, patientId);
    var intake = 0.0;
    var output = 0.0;
    var unknown = 0;
    for (final movement in movements) {
      if (movement.clinicId != clinicId ||
          movement.stayId != stayId ||
          movement.patientId != patientId) {
        throw const FormatException('Movimiento de otra estancia o paciente.');
      }
      if (movement.direction == FluidDirection.observation) continue;
      if (movement.volumeMl == null) {
        unknown++;
      } else if (movement.direction == FluidDirection.intake) {
        intake += movement.volumeMl!;
      } else {
        output += movement.volumeMl!;
      }
    }
    return HospitalFluidSummary._(intake, output, unknown);
  }

  final double knownIntakeMl, knownOutputMl;
  final int unknownCount;
  bool get hasUnknownVolumes => unknownCount != 0;
  double? get knownNetMl =>
      hasUnknownVolumes ? null : knownIntakeMl - knownOutputMl;
}
