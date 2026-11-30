class AnesthesiaRecord {
  AnesthesiaRecord({
    required Map<String, String> fields,
    required List<(DateTime, Map<String, String>)> readings,
  }) : fields = Map.unmodifiable(fields),
       readings = List.unmodifiable(readings.map(
         (reading) => (reading.$1.toUtc(), Map<String, String>.unmodifiable(reading.$2)),
       ));

  final Map<String, String> fields;
  final List<(DateTime, Map<String, String>)> readings;

  Map<String, dynamic> toJson() => {
    'schema_version': 1,
    'fields': fields,
    'readings': [
      for (final (time, values) in readings)
        {'observed_at': time.toIso8601String(), 'values': values},
    ],
  };

  factory AnesthesiaRecord.fromJson(Map<String, dynamic> json) {
    if (json['schema_version'] != 1) {
      throw const FormatException('Versión de registro no compatible.');
    }
    return AnesthesiaRecord(
      fields: Map<String, String>.from(json['fields'] as Map),
      readings: [
        for (final row in json['readings'] as List)
          (DateTime.parse(row['observed_at'] as String),
           Map<String, String>.from(row['values'] as Map)),
      ],
    );
  }
}
