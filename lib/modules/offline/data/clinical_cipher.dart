import 'dart:convert';
import 'package:cryptography/cryptography.dart';

/// Key provision and lifecycle belong to the platform secure storage layer.
class ClinicalCipher {
  ClinicalCipher(this.key);
  final SecretKey key;
  final _algorithm = AesGcm.with256bits();

  List<int> _aad(List<String> scope) {
    if (scope.length != 5 || scope.any((value) => value.trim().isEmpty)) {
      throw ArgumentError('Expected user, clinic, patient, case and episode');
    }
    return utf8.encode(jsonEncode(['vetdosis-clinical-draft-v1', ...scope]));
  }

  Future<String> seal(Map<String, Object?> payload, List<String> scope) async {
    final box = await _algorithm.encrypt(
      utf8.encode(jsonEncode(payload)),
      secretKey: key,
      aad: _aad(scope),
    );
    return jsonEncode({
      'v': 1,
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    });
  }

  Future<Map<String, Object?>> open(String envelope, List<String> scope) async {
    final row = jsonDecode(envelope) as Map;
    if (row['v'] != 1) throw const FormatException('Unsupported cipher version');
    final box = SecretBox(
      base64Decode(row['ciphertext'] as String),
      nonce: base64Decode(row['nonce'] as String),
      mac: Mac(base64Decode(row['mac'] as String)),
    );
    final bytes = await _algorithm.decrypt(box, secretKey: key, aad: _aad(scope));
    return Map<String, Object?>.from(jsonDecode(utf8.decode(bytes)) as Map);
  }
}
