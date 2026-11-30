import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/emergency/domain/emergency_pending_event.dart';

void main() {
  test('restored attempted event preserves operation identity and capture time', () {
    final fields = {'reason': 'Synthetic'};
    final event = EmergencyPendingEvent(operationId: 'stable-operation',
      kind: 'intake', observedAt: DateTime.utc(2026, 11, 30), fields: fields);
    fields['reason'] = 'changed';
    final restored = EmergencyPendingEvent.fromJson(
      Map<String, Object?>.from(jsonDecode(jsonEncode(event.markAttempted().toJson())) as Map));
    expect(restored.attempted, isTrue);
    expect(restored.operationId, event.operationId);
    expect(restored.observedAt, event.observedAt);
    expect(restored.fields['reason'], 'Synthetic');
    expect(restored.toJson(), event.markAttempted().toJson());
  });
}
