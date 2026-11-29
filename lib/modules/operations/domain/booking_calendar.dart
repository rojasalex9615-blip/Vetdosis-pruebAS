abstract interface class AppointmentBookingRepository {
  Future<Map<String, dynamic>> bookingCalendar(
    String clinic,
    DateTime month,
    String? professional,
  );
  Future<void> saveBookingHours(
    String clinic,
    Map<String, dynamic> config,
    int revision,
    String operation,
  );
}

class BookingDay {
  BookingDay({
    required this.free,
    required this.total,
    required this.booked,
    required this.slots,
    this.availableMinutes,
    this.maximumFreeMinutes,
    this.freeWindows = const [],
  });
  final int free, total, booked;
  final int? availableMinutes, maximumFreeMinutes;
  final List<Map<String, dynamic>> freeWindows;
  final List<Map<String, dynamic>> slots;
  factory BookingDay.read(Map<String, dynamic> row) {
    final free = row['free'], total = row['total'], booked = row['booked'];
    final rawSlots = row['slots'];
    if (free is! int ||
        total is! int ||
        booked is! int ||
        free < 0 ||
        total < free ||
        booked < 0 ||
        rawSlots is! List ||
        rawSlots.length != total) {
      throw const FormatException('Disponibilidad incompleta.');
    }
    final slots = <Map<String, dynamic>>[];
    for (final raw in rawSlots) {
      if (raw is! Map ||
          raw['free'] is! bool ||
          DateTime.tryParse('${raw['start']}') == null ||
          DateTime.tryParse('${raw['end']}') == null ||
          !RegExp(r'^\d{2}:\d{2}$').hasMatch('${raw['label']}')) {
        throw const FormatException('Horario de disponibilidad incompleto.');
      }
      slots.add(Map<String, dynamic>.from(raw));
    }
    if (slots.where((s) => s['free'] == true).length != free) {
      throw const FormatException('Conteo de espacios inconsistente.');
    }
    final minutes = row['available_minutes'],
        maximum = row['maximum_free_minutes'];
    final rawWindows = row['free_windows'];
    final windows = <Map<String, dynamic>>[];
    if (minutes != null || maximum != null || rawWindows != null) {
      if (minutes is! int ||
          maximum is! int ||
          minutes < 0 ||
          maximum < 0 ||
          maximum > minutes ||
          rawWindows is! List) {
        throw const FormatException('Intervalos disponibles incompletos.');
      }
      for (final raw in rawWindows) {
        if (raw is! Map ||
            DateTime.tryParse('${raw['start']}') == null ||
            DateTime.tryParse('${raw['end']}') == null ||
            raw['label'] is! String) {
          throw const FormatException('Intervalo disponible inválido.');
        }
        windows.add(Map<String, dynamic>.from(raw));
      }
    }
    return BookingDay(
      free: free,
      total: total,
      booked: booked,
      slots: slots,
      availableMinutes: minutes as int?,
      maximumFreeMinutes: maximum as int?,
      freeWindows: windows,
    );
  }
  bool get hasAvailability =>
      availableMinutes == null ? free > 0 : availableMinutes! > 0;
  bool get limited => availableMinutes == null
      ? free <= 2
      : availableMinutes! <= 120 || (maximumFreeMinutes ?? 0) < 60;
  String get label => availableMinutes != null
      ? availableMinutes == 0
            ? 'Sin espacios disponibles'
            : 'Disponible · $availableMinutes min libres'
      : total == 0
      ? 'Sin horario disponible'
      : free == 0
      ? 'Sin espacios'
      : free <= 2
      ? '$free espacios disponibles'
      : 'Disponible · $free espacios';
}
