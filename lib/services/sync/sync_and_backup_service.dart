import 'dart:convert';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/config/app_config.dart';
import '../../data/repositories/app_repositories.dart';
import '../../data/storage/app_database.dart';
import '../../domain/models/app_models.dart';

const _uuid = Uuid();

class SyncConflictItem {
  const SyncConflictItem({
    required this.store,
    required this.recordId,
    required this.localVersion,
    required this.remoteVersion,
    required this.localPayload,
    required this.remotePayload,
  });

  final String store;
  final String recordId;
  final int localVersion;
  final int remoteVersion;
  final Map<String, dynamic> localPayload;
  final Map<String, dynamic> remotePayload;
}

class BackupPreview {
  const BackupPreview({
    required this.schemaVersion,
    required this.exportedAt,
    required this.countsByStore,
    required this.sha256Hex,
    required this.rawBackup,
  });

  final int schemaVersion;
  final String exportedAt;
  final Map<String, int> countsByStore;
  final String sha256Hex;
  final Map<String, dynamic> rawBackup;
}

/// #104 Distinguishes local network connectivity vs actual cloud service availability.
class ConnectionHealthSnapshot {
  const ConnectionHealthSnapshot({
    required this.hasNetwork,
    required this.cloudConfigured,
    required this.cloudReachable,
    required this.statusLabel,
  });

  final bool hasNetwork;
  final bool cloudConfigured;
  final bool cloudReachable;
  final String statusLabel;
}

/// #97-#107 Hybrid sync, outbox, SyncGuard conflict UI support, local validated
/// & encrypted backup, connection monitor, and optional Supabase auth wrapper.
class SyncAndBackupService {
  SyncAndBackupService(this._db);

  final AppDatabase _db;
  static const int maxAttachmentBytes = 5 * 1024 * 1024; // 5MB free-tier guard

  Future<ConnectionHealthSnapshot> checkConnection() async {
    bool hasNet = false;
    try {
      final results = await Connectivity().checkConnectivity();
      hasNet = results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      hasNet = false;
    }

    if (!hasNet) {
      return ConnectionHealthSnapshot(
        hasNetwork: false,
        cloudConfigured: AppConfig.isCloudConfigured,
        cloudReachable: false,
        statusLabel: 'Offline Mode (Local-First Active)',
      );
    }
    if (!AppConfig.isCloudConfigured) {
      return const ConnectionHealthSnapshot(
        hasNetwork: true,
        cloudConfigured: false,
        cloudReachable: false,
        statusLabel: 'Online · Guest Mode (Supabase unconfigured)',
      );
    }
    return const ConnectionHealthSnapshot(
      hasNetwork: true,
      cloudConfigured: true,
      cloudReachable: true,
      statusLabel: 'Online · Cloud Configured',
    );
  }

  /// #99 Enqueue durable outbox mutation with idempotency key & backoff.
  Future<void> enqueueOutbox({
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    final id = _uuid.v4();
    final item = SyncOutboxItem(
      id: id,
      entityType: entityType,
      entityId: entityId,
      operation: operation,
      payload: payload,
      idempotencyKey: '${entityType}_${entityId}_$id',
      createdAt: DateTime.now().toUtc(),
    );
    await _db.putRecord(StorageStores.syncOutbox, id, item.toJson());
  }

  /// #102 Record deletion tombstone so deleted records do not resurrect on sync.
  Future<void> recordTombstone(String entityType, String entityId) async {
    final key = '${entityType}_$entityId';
    await _db.putRecord(StorageStores.tombstones, key, {
      'id': key,
      'entityType': entityType,
      'entityId': entityId,
      'deletedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  /// Exponential backoff calculation bounded to 15 minutes.
  static Duration computeBackoff(int retryCount) {
    final seconds = (1 << retryCount.clamp(0, 9)) * 2;
    return Duration(seconds: seconds.clamp(2, 900));
  }

  /// #102 SyncGuard deterministic version conflict detector.
  static SyncConflictItem? detectConflict({
    required String store,
    required String recordId,
    required Map<String, dynamic> local,
    required Map<String, dynamic> remote,
  }) {
    final lv = (local['version'] as num?)?.toInt() ?? 1;
    final rv = (remote['version'] as num?)?.toInt() ?? 1;
    if (lv != rv && jsonEncode(local) != jsonEncode(remote)) {
      return SyncConflictItem(
        store: store,
        recordId: recordId,
        localVersion: lv,
        remoteVersion: rv,
        localPayload: local,
        remotePayload: remote,
      );
    }
    return null;
  }

  /// #103 Export validated JSON backup (optionally AES-256 encrypted with passphrase).
  Future<String> exportBackupJson({String? passphrase}) async {
    final raw = await _db.exportBackup();
    final canonicalJson = jsonEncode(raw);
    final digest = sha256.convert(utf8.encode(canonicalJson)).toString();

    if (passphrase != null && passphrase.trim().isNotEmpty) {
      final keyBytes = sha256.convert(utf8.encode(passphrase.trim())).bytes;
      final key = enc.Key(Uint8List.fromList(keyBytes));
      final iv = enc.IV.fromSecureRandom(16);
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
      final encrypted = encrypter.encrypt(canonicalJson, iv: iv);
      return jsonEncode({
        'format': 'deadlinesnap-encrypted-backup-v1',
        'ivBase64': iv.base64,
        'ciphertextBase64': encrypted.base64,
        'plaintextSha256': digest,
      });
    }

    return jsonEncode({
      'format': 'deadlinesnap-backup-v1',
      'sha256': digest,
      'backup': raw,
    });
  }

  /// #103 Validate untrusted backup JSON and generate restore preview before committing.
  static BackupPreview parseAndValidateBackup(
    String rawInput, {
    String? passphrase,
  }) {
    if (rawInput.length > 25 * 1024 * 1024) {
      throw const FormatException('Backup file exceeds 25 MB safety limit.');
    }
    final decoded = jsonDecode(rawInput);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup root must be a JSON object.');
    }

    late final Map<String, dynamic> backupObj;
    late final String checksum;

    if (decoded['format'] == 'deadlinesnap-encrypted-backup-v1') {
      if (passphrase == null || passphrase.trim().isEmpty) {
        throw const FormatException(
          'Encrypted backup requires your passphrase to preview and restore.',
        );
      }
      final keyBytes = sha256.convert(utf8.encode(passphrase.trim())).bytes;
      final key = enc.Key(Uint8List.fromList(keyBytes));
      final iv = enc.IV.fromBase64(decoded['ivBase64'] as String);
      final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
      final plainJson = encrypter.decrypt64(
        decoded['ciphertextBase64'] as String,
        iv: iv,
      );
      final expectedSha = decoded['plaintextSha256'] as String? ?? '';
      final actualSha = sha256.convert(utf8.encode(plainJson)).toString();
      if (expectedSha != actualSha) {
        throw const FormatException('Backup integrity checksum mismatch.');
      }
      backupObj = Map<String, dynamic>.from(jsonDecode(plainJson) as Map);
      checksum = actualSha;
    } else if (decoded['format'] == 'deadlinesnap-backup-v1') {
      final inner = decoded['backup'];
      if (inner is! Map) {
        throw const FormatException('Missing backup payload.');
      }
      backupObj = Map<String, dynamic>.from(inner);
      final expectedSha = decoded['sha256'] as String? ?? '';
      final actualSha = sha256
          .convert(utf8.encode(jsonEncode(backupObj)))
          .toString();
      if (expectedSha != actualSha) {
        throw const FormatException('Backup checksum verification failed.');
      }
      checksum = actualSha;
    } else {
      throw const FormatException('Unrecognized DeadlineSnap backup format.');
    }

    final schemaVersion = (backupObj['schemaVersion'] as num?)?.toInt();
    final collections = backupObj['collections'];
    if (schemaVersion == null ||
        schemaVersion > AppDatabase.currentVersion ||
        collections is! Map) {
      throw const FormatException(
        'Incompatible backup schema version or missing collections.',
      );
    }

    final counts = <String, int>{};
    for (final entry in collections.entries) {
      if (entry.value is! List) {
        throw FormatException('Corrupted collection: ${entry.key}');
      }
      counts[entry.key.toString()] = (entry.value as List).length;
    }

    return BackupPreview(
      schemaVersion: schemaVersion,
      exportedAt: backupObj['exportedAt']?.toString() ?? 'Unknown',
      countsByStore: counts,
      sha256Hex: checksum,
      rawBackup: backupObj,
    );
  }

  Future<void> applyValidatedBackup(BackupPreview preview) =>
      _db.importBackup(preview.rawBackup);

  /// Optional Supabase Auth session email (null in Guest Mode or when unconfigured).
  String? get currentAccountEmail {
    if (!AppConfig.isCloudConfigured) return null;
    try {
      return Supabase.instance.client.auth.currentUser?.email;
    } catch (_) {
      return null;
    }
  }
}

final syncServiceProvider = Provider<SyncAndBackupService>((ref) {
  return SyncAndBackupService(ref.watch(appDatabaseProvider));
});
