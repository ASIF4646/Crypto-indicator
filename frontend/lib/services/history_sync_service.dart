import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'history_vault.dart';

/// Encrypted on-device history. The file contains only an AES-GCM envelope.
class EncryptedHistoryStore {
  EncryptedHistoryStore(this.vault, {this.scopeId = 'guest'});

  final HistoryVault vault;
  final String scopeId;
  static const int _maximumRecords = 5000;

  Future<File> _historyFile() async {
    final directory = await getApplicationSupportDirectory();
    await directory.create(recursive: true);
    final safeScope = scopeId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final fileName = 'marketpilot_history_v1_' + safeScope + '.enc';
    return File('${directory.path}${Platform.pathSeparator}' + fileName);
  }

  Future<List<Map<String, dynamic>>> readAll(SecretKey localKey) async {
    final file = await _historyFile();
    if (!await file.exists()) return <Map<String, dynamic>>[];
    final encrypted = await file.readAsString();
    if (encrypted.trim().isEmpty) return <Map<String, dynamic>>[];
    final clear = await vault.decryptText(encrypted, localKey);
    final decoded = jsonDecode(clear) as Map<String, dynamic>;
    final rows = decoded['records'] as List<dynamic>? ?? const [];
    return rows
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList(growable: true);
  }

  Future<void> append(
    Map<String, dynamic> record,
    SecretKey localKey,
  ) async {
    final records = await readAll(localKey);
    final id = record['id']?.toString();
    if (id == null || id.isEmpty) {
      throw ArgumentError('History records must have a stable id.');
    }
    if (records.any((item) => item['id'] == id)) return;
    records.add(Map<String, dynamic>.from(record));
    if (records.length > _maximumRecords) {
      records.removeRange(0, records.length - _maximumRecords);
    }
    await replaceAll(records, localKey);
  }

  Future<void> replaceAll(
    List<Map<String, dynamic>> records,
    SecretKey localKey,
  ) async {
    final bounded = records.length > _maximumRecords
        ? records.sublist(records.length - _maximumRecords)
        : records;
    final encrypted = await vault.encryptText(
      jsonEncode({'version': 1, 'records': bounded}),
      localKey,
    );
    final file = await _historyFile();
    await file.writeAsString(encrypted, flush: true);
  }

  String createRecordId() {
    final random = Random.secure();
    return List<int>.generate(16, (_) => random.nextInt(256))
        .map((value) => value.toRadixString(16).padLeft(2, '0'))
        .join();
  }
}

/// Private per-account sync. Cloud rows contain encrypted JSON only.
class PrivateHistorySyncService {
  PrivateHistorySyncService({
    required SupabaseClient client,
    required HistoryVault vault,
    required EncryptedHistoryStore localStore,
  })  : _client = client,
        _vault = vault,
        _localStore = localStore;

  final SupabaseClient _client;
  final HistoryVault _vault;
  final EncryptedHistoryStore _localStore;

  Future<void> sync({
    required SecretKey localKey,
    required SecretKey accountVaultKey,
    required String deviceId,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('Sign in before syncing private history.');
    }

    final localRecords = await _localStore.readAll(localKey);
    final localById = <String, Map<String, dynamic>>{
      for (final record in localRecords) record['id'].toString(): record,
    };

    final remoteRows = await _readAllRemoteRows(user.id);
    final remoteIds = remoteRows.map((row) => row['id'].toString()).toSet();

    final uploads = <Map<String, dynamic>>[];
    for (final record in localRecords) {
      final id = record['id'].toString();
      if (remoteIds.contains(id)) continue;
      uploads.add({
        'id': id,
        'user_id': user.id,
        'device_id': deviceId,
        'ciphertext': await _vault.encryptText(jsonEncode(record), accountVaultKey),
      });
    }

    // Insert in small batches. Events are immutable; no client-side overwrite.
    for (var offset = 0; offset < uploads.length; offset += 100) {
      final end = (offset + 100 < uploads.length) ? offset + 100 : uploads.length;
      await _client.from('private_history_events').insert(uploads.sublist(offset, end));
    }

    final merged = <String, Map<String, dynamic>>{...localById};
    for (final row in remoteRows) {
      final id = row['id'].toString();
      if (merged.containsKey(id)) continue;
      final clear = await _vault.decryptText(
        row['ciphertext'] as String,
        accountVaultKey,
      );
      final record = Map<String, dynamic>.from(jsonDecode(clear) as Map);
      if (record['id']?.toString() != id) {
        throw const FormatException('Encrypted history event id does not match its cloud row.');
      }
      merged[id] = record;
    }

    final sorted = merged.values.toList()
      ..sort((a, b) => (a['created_at'] ?? '').toString()
          .compareTo((b['created_at'] ?? '').toString()));
    await _localStore.replaceAll(sorted, localKey);
  }

  Future<void> uploadRecord({
    required Map<String, dynamic> record,
    required SecretKey accountVaultKey,
    required String deviceId,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) return;
    final id = record['id']?.toString();
    if (id == null || id.isEmpty) {
      throw ArgumentError('History records must have a stable id.');
    }
    await _client.from('private_history_events').insert({
      'id': id,
      'user_id': user.id,
      'device_id': deviceId,
      'ciphertext': await _vault.encryptText(jsonEncode(record), accountVaultKey),
    });
  }

  Future<List<Map<String, dynamic>>> _readAllRemoteRows(String userId) async {
    const pageSize = 500;
    var offset = 0;
    final rows = <Map<String, dynamic>>[];
    while (true) {
      final page = await _client
          .from('private_history_events')
          .select('id,ciphertext,created_at')
          .eq('user_id', userId)
          .order('created_at')
          .range(offset, offset + pageSize - 1);
      final items = List<Map<String, dynamic>>.from(page);
      rows.addAll(items);
      if (items.length < pageSize) break;
      offset += pageSize;
    }
    return rows;
  }
}
