import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:marketpilot_ai/services/history_vault.dart';

void main() {
  test('AES-GCM history envelope round-trips', () async {
    final vault = HistoryVault();
    final key = SecretKey(List<int>.filled(32, 7));
    const clearText = '{"symbol":"BTCUSDT","private_note":"my own history"}';

    final encrypted = await vault.encryptText(clearText, key);
    expect(encrypted, isNot(contains('private_note')));
    expect(await vault.decryptText(encrypted, key), clearText);
  });

  test('AES-GCM rejects a modified ciphertext', () async {
    final vault = HistoryVault();
    final key = SecretKey(List<int>.filled(32, 9));
    final encrypted = await vault.encryptText('secret history', key);
    final envelope = jsonDecode(encrypted) as Map<String, dynamic>;
    final bytes = base64Decode(envelope['ciphertext'] as String);
    bytes[0] = bytes[0] ^ 1;
    envelope['ciphertext'] = base64Encode(bytes);

    await expectLater(
      vault.decryptText(jsonEncode(envelope), key),
      throwsA(anything),
    );
  });
}
