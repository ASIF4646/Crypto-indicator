import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Key management for local history and the optional end-to-end encrypted
/// account vault. Passphrases are never sent to the sync provider.
class HistoryVault {
  HistoryVault({
    FlutterSecureStorage? secureStorage,
    SupabaseClient? supabase,
  })  : _secureStorage = secureStorage ?? const FlutterSecureStorage(),
        _supabase = supabase;

  static const int _keyVersion = 1;
  static const int _pbkdf2Iterations = 250000;
  static const String _verificationText = 'MarketPilot private vault v1';
  static const String _localKeyPrefix = 'marketpilot_local_history_key_v1_';
  static const String _deviceIdName = 'marketpilot_device_id_v1';

  final FlutterSecureStorage _secureStorage;
  final SupabaseClient? _supabase;

  final AesGcm _aes = AesGcm.with256bits();

  Future<String> loadOrCreateDeviceId() async {
    final existing = await _secureStorage.read(key: _deviceIdName);
    if (existing != null && existing.isNotEmpty) return existing;
    final value = base64UrlEncode(_randomBytes(18)).replaceAll('=', '');
    await _secureStorage.write(key: _deviceIdName, value: value);
    return value;
  }

  Future<SecretKey> loadOrCreateLocalKey({String scopeId = 'guest'}) async {
    final keyName = _localKeyPrefix + scopeId;
    final existing = await _secureStorage.read(key: keyName);
    if (existing != null) {
      return SecretKey(base64Decode(existing));
    }
    final bytes = _randomBytes(32);
    await _secureStorage.write(key: keyName, value: base64Encode(bytes));
    return SecretKey(bytes);
  }

  /// Unlocks or creates the user's cloud vault.
  ///
  /// The Supabase row contains only a random salt and an encrypted verifier.
  /// The passphrase is used locally to derive the AES key and is never uploaded.
  Future<SecretKey> unlockCloudVault(String passphrase) async {
    if (passphrase.trim().length < 12) {
      throw ArgumentError('Use a vault passphrase with at least 12 characters.');
    }
    final client = _supabase;
    if (client == null) {
      throw StateError('Private cloud sync is not configured for this build.');
    }
    final user = client.auth.currentUser;
    if (user == null) {
      throw StateError('Sign in before unlocking private history sync.');
    }

    final metadata = await client
        .from('private_vault_metadata')
        .select('salt_base64,key_check_ciphertext,key_version')
        .eq('user_id', user.id)
        .maybeSingle();

    if (metadata == null) {
      final salt = _randomBytes(16);
      final key = await _deriveKey(passphrase, salt);
      final verifier = await encryptText(_verificationText, key);
      try {
        await client.from('private_vault_metadata').insert({
          'user_id': user.id,
          'salt_base64': base64Encode(salt),
          'key_check_ciphertext': verifier,
          'key_version': _keyVersion,
        });
      } catch (_) {
        // A second device may have created the metadata at the same time.
        final raced = await client
            .from('private_vault_metadata')
            .select('salt_base64,key_check_ciphertext,key_version')
            .eq('user_id', user.id)
            .maybeSingle();
        if (raced == null) rethrow;
        final racedKey = await _deriveKey(
          passphrase,
          base64Decode(raced['salt_base64'] as String),
        );
        final check = await decryptText(
          raced['key_check_ciphertext'] as String,
          racedKey,
        );
        if (check != _verificationText) {
          throw StateError('The vault passphrase is incorrect.');
        }
        await _saveAccountKey(user.id, racedKey);
        return racedKey;
      }
      await _saveAccountKey(user.id, key);
      return key;
    }

    if ((metadata['key_version'] as num?)?.toInt() != _keyVersion) {
      throw StateError('This vault uses an unsupported encryption version.');
    }
    final key = await _deriveKey(
      passphrase,
      base64Decode(metadata['salt_base64'] as String),
    );
    final check = await decryptText(
      metadata['key_check_ciphertext'] as String,
      key,
    );
    if (check != _verificationText) {
      throw StateError('The vault passphrase is incorrect.');
    }
    await _saveAccountKey(user.id, key);
    return key;
  }

  Future<SecretKey?> loadSavedAccountKey() async {
    final user = _supabase?.auth.currentUser;
    if (user == null) return null;
    final value = await _secureStorage.read(key: _accountKeyName(user.id));
    if (value == null) return null;
    return SecretKey(base64Decode(value));
  }

  Future<void> forgetSavedAccountKey({String? userId}) async {
    final id = userId ?? _supabase?.auth.currentUser?.id;
    if (id != null) {
      await _secureStorage.delete(key: _accountKeyName(id));
    }
  }

  Future<String> encryptText(String clearText, SecretKey key) async {
    final box = await _aes.encrypt(
      utf8.encode(clearText),
      secretKey: key,
      nonce: _randomBytes(12),
    );
    return jsonEncode({
      'v': _keyVersion,
      'nonce': base64Encode(box.nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    });
  }

  Future<String> decryptText(String encoded, SecretKey key) async {
    final value = jsonDecode(encoded) as Map<String, dynamic>;
    if ((value['v'] as num?)?.toInt() != _keyVersion) {
      throw FormatException('Unsupported encrypted history version.');
    }
    final box = SecretBox(
      base64Decode(value['ciphertext'] as String),
      nonce: base64Decode(value['nonce'] as String),
      mac: Mac(base64Decode(value['mac'] as String)),
    );
    final clear = await _aes.decrypt(box, secretKey: key);
    return utf8.decode(clear);
  }

  Future<SecretKey> _deriveKey(String passphrase, List<int> salt) async {
    final derivation = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: _pbkdf2Iterations,
      bits: 256,
    );
    return derivation.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }

  Future<void> _saveAccountKey(String userId, SecretKey key) async {
    await _secureStorage.write(
      key: _accountKeyName(userId),
      value: base64Encode(await key.extractBytes()),
    );
  }

  String _accountKeyName(String userId) => 'marketpilot_vault_v1_$userId';

  List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }
}
