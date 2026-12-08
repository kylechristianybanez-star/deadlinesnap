import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

class _SqliteTx implements AppDatabaseTx {
  _SqliteTx(this._executor);

  final DatabaseExecutor _executor;

  @override
  Future<void> putRecord(
    String store,
    String id,
    Map<String, dynamic> data, {
    String? searchText,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final encoded = jsonEncode(data);
    await _executor.insert('kv_records', {
      'store': store,
      'id': id,
      'payload_json': encoded,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    if (searchText != null) {
      await _executor.insert('search_index', {
        'store': store,
        'id': id,
        'title': (data['title'] ?? data['name'] ?? data['code'] ?? id)
            .toString(),
        'body': searchText.toLowerCase(),
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  @override
  Future<Map<String, dynamic>?> getRecord(String store, String id) async {
    final rows = await _executor.query(
      'kv_records',
      columns: ['payload_json'],
      where: 'store = ? AND id = ?',
      whereArgs: [store, id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final raw = rows.first['payload_json'] as String;
    return Map<String, dynamic>.from(jsonDecode(raw) as Map);
  }

  @override
  Future<List<Map<String, dynamic>>> listRecords(String store) async {
    final rows = await _executor.query(
      'kv_records',
      columns: ['payload_json'],
      where: 'store = ?',
      whereArgs: [store],
      orderBy: 'updated_at DESC',
    );
    return rows
        .map(
          (r) => Map<String, dynamic>.from(
            jsonDecode(r['payload_json'] as String) as Map,
          ),
        )
        .toList();
  }

  @override
  Future<void> deleteRecord(String store, String id) async {
    await _executor.delete(
      'kv_records',
      where: 'store = ? AND id = ?',
      whereArgs: [store, id],
    );
    await _executor.delete(
      'search_index',
      where: 'store = ? AND id = ?',
      whereArgs: [store, id],
    );
  }

  @override
  Future<void> clearStore(String store) async {
    await _executor.delete(
      'kv_records',
      where: 'store = ?',
      whereArgs: [store],
    );
    await _executor.delete(
      'search_index',
      where: 'store = ?',
      whereArgs: [store],
    );
  }
}

/// Native SQLite implementation with WAL, foreign keys, indexed search,
/// versioned migrations (v1 -> v2), and atomic transactions.
class SqliteStorageEngine implements AppDatabase {
  SqliteStorageEngine({this.dbPathOverride, this.factoryOverride});

  final String? dbPathOverride;
  final DatabaseFactory? factoryOverride;

  Database? _db;
  int _schemaVersion = 0;

  @override
  int get schemaVersion => _schemaVersion;

  @override
  bool get isInitialized => _db != null && _db!.isOpen;

  @override
  Future<void> init({int? targetVersion}) async {
    if (isInitialized) return;
    final version = targetVersion ?? AppDatabase.currentVersion;
    final factory = factoryOverride ?? databaseFactory;

    final String dbPath;
    if (dbPathOverride != null) {
      dbPath = dbPathOverride!;
    } else {
      final base = await getDatabasesPath();
      dbPath = p.join(base, 'deadlinesnap_v2.db');
    }

    _db = await factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: version,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, ver) async {
          await _createV1(db);
          if (ver >= 2) {
            await _migrateV1ToV2(db);
          }
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2 && newVersion >= 2) {
            await _migrateV1ToV2(db);
          }
        },
      ),
    );
    _schemaVersion = await _db!.getVersion();
  }

  Future<void> _createV1(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS kv_records (
        store TEXT NOT NULL,
        id TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        PRIMARY KEY (store, id)
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_kv_store_updated ON kv_records (store, updated_at DESC)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS search_index (
        store TEXT NOT NULL,
        id TEXT NOT NULL,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        PRIMARY KEY (store, id)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS schema_meta (
        meta_key TEXT PRIMARY KEY,
        meta_value TEXT NOT NULL
      )
    ''');
    await db.insert('schema_meta', {
      'meta_key': 'v1_created_at',
      'meta_value': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> _migrateV1ToV2(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ai_audit_quota (
        account_scope TEXT PRIMARY KEY,
        requests_today INTEGER NOT NULL DEFAULT 0,
        tokens_today INTEGER NOT NULL DEFAULT 0,
        reset_date TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_search_body ON search_index (body)',
    );
    await db.insert('schema_meta', {
      'meta_key': 'v2_migrated_at',
      'meta_value': DateTime.now().toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Database get _requireDb {
    final db = _db;
    if (db == null || !db.isOpen) {
      throw StateError('SqliteStorageEngine is not initialized.');
    }
    return db;
  }

  @override
  Future<void> putRecord(
    String store,
    String id,
    Map<String, dynamic> data, {
    String? searchText,
  }) =>
      _SqliteTx(_requireDb).putRecord(store, id, data, searchText: searchText);

  @override
  Future<Map<String, dynamic>?> getRecord(String store, String id) =>
      _SqliteTx(_requireDb).getRecord(store, id);

  @override
  Future<List<Map<String, dynamic>>> listRecords(String store) =>
      _SqliteTx(_requireDb).listRecords(store);

  @override
  Future<void> deleteRecord(String store, String id) =>
      _SqliteTx(_requireDb).deleteRecord(store, id);

  @override
  Future<void> clearStore(String store) =>
      _SqliteTx(_requireDb).clearStore(store);

  @override
  Future<void> runInTransaction(
    Future<void> Function(AppDatabaseTx tx) action,
  ) async {
    await _requireDb.transaction((txn) async {
      await action(_SqliteTx(txn));
    });
  }

  @override
  Future<List<SearchHit>> searchAll(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final rows = await _requireDb.query(
      'search_index',
      where: 'LOWER(title) LIKE ? OR body LIKE ?',
      whereArgs: ['%$q%', '%$q%'],
      limit: 80,
    );
    return rows
        .map(
          (r) => SearchHit(
            store: r['store'] as String,
            id: r['id'] as String,
            title: r['title'] as String,
            snippet: (r['body'] as String).length > 140
                ? '${(r['body'] as String).substring(0, 140)}...'
                : r['body'] as String,
          ),
        )
        .toList();
  }

  @override
  Future<Map<String, dynamic>> exportBackup() async {
    final collections = <String, List<Map<String, dynamic>>>{};
    for (final store in StorageStores.allStores) {
      collections[store] = await listRecords(store);
    }
    return {
      'schemaVersion': _schemaVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'collections': collections,
    };
  }

  @override
  Future<void> importBackup(Map<String, dynamic> backup) async {
    final collections = backup['collections'];
    if (collections is! Map) {
      throw const FormatException('Invalid backup: missing collections map.');
    }
    await runInTransaction((tx) async {
      for (final store in StorageStores.allStores) {
        await tx.clearStore(store);
        final items = collections[store];
        if (items == null) continue;
        if (items is! List) {
          throw FormatException('Invalid backup collection: $store');
        }
        final isSearchable = StorageStores.searchableStores.contains(store);
        for (final item in items) {
          if (item is! Map) {
            throw FormatException('Invalid record in $store');
          }
          final map = Map<String, dynamic>.from(item);
          final fallbackId = store == StorageStores.preferences
              ? 'user_preferences'
              : 'singleton';
          final id = (map['id'] ?? fallbackId).toString();
          await tx.putRecord(
            store,
            id,
            map,
            searchText: isSearchable
                ? map.values.whereType<String>().join(' ')
                : null,
          );
        }
      }
    });
  }

  @override
  Future<void> clearAllData() async {
    await _requireDb.transaction((txn) async {
      await txn.delete('kv_records');
      await txn.delete('search_index');
      await txn.delete('ai_audit_quota');
    });
  }

  @override
  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}
