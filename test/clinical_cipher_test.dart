import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vetdosis_pro/modules/offline/data/clinical_cipher.dart';

void main() {
  test('encrypted draft roundtrip, random nonce and authenticated scope', () async {
    final cipher = ClinicalCipher(await AesGcm.with256bits().newSecretKey());
    const scope = ['user', 'clinic', 'patient', 'case', 'episode'];
    const payload = {'notes': 'Synthetic clinical record'};
    final first = await cipher.seal(payload, scope);
    final second = await cipher.seal(payload, scope);
    expect(first, isNot(contains(payload['notes']!)));
    expect(first, isNot(second));
    expect(await cipher.open(first, scope), payload);
    for (var i = 0; i < scope.length; i++) {
      final changed = [...scope];
      changed[i] = 'different';
      await expectLater(cipher.open(first, changed), throwsA(isA<SecretBoxAuthenticationError>()));
    }
    final wrong = ClinicalCipher(await AesGcm.with256bits().newSecretKey());
    await expectLater(wrong.open(first, scope), throwsA(isA<SecretBoxAuthenticationError>()));
    final row = jsonDecode(first) as Map;
    final bytes = base64Decode(row['ciphertext'] as String);
    bytes[0] ^= 1;
    row['ciphertext'] = base64Encode(bytes);
    await expectLater(cipher.open(jsonEncode(row), scope), throwsA(isA<SecretBoxAuthenticationError>()));
  });
}
