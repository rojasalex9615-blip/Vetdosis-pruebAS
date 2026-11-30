import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/services.dart';

class AndroidClinicalCipher {
  const AndroidClinicalCipher();
  static const _channel = MethodChannel('vetdosis/clinical_drafts');

  Uint8List _aad(List<String> scope) {
    if (scope.length != 5 || scope.any((value) => value.trim().isEmpty)) {
      throw ArgumentError('Expected user, clinic, patient, case and episode');
    }
    return Uint8List.fromList(utf8.encode(jsonEncode(['vetdosis-android-draft-v1', ...scope])));
  }

  Future<String> seal(Map<String, Object?> payload, List<String> scope) async {
    final result = await _channel.invokeMapMethod<String, Uint8List>('seal', {
      'data': Uint8List.fromList(utf8.encode(jsonEncode(payload))),
      'aad': _aad(scope),
    });
    if (result == null) throw StateError('Encryption unavailable');
    return jsonEncode({
      'v': 1,
      'provider': 'android-keystore',
      'nonce': base64Encode(result['nonce']!),
      'data': base64Encode(result['data']!),
    });
  }

  Future<Map<String, Object?>> open(String envelope, List<String> scope) async {
    final row = jsonDecode(envelope) as Map;
    if (row['v'] != 1 || row['provider'] != 'android-keystore') {
      throw const FormatException('Unsupported cipher envelope');
    }
    final result = await _channel.invokeMethod<Uint8List>('open', {
      'data': base64Decode(row['data'] as String),
      'nonce': base64Decode(row['nonce'] as String),
      'aad': _aad(scope),
    });
    if (result == null) throw StateError('Decryption unavailable');
    return Map<String, Object?>.from(jsonDecode(utf8.decode(result)) as Map);
  }
}
