import 'package:idb_shim/idb_browser.dart';

import 'app_database.dart';

class _IdbTx implements AppDatabaseTx {
  _IdbTx(this._db);
  final Database _db;

  @override
  Future<void> putRecord(
    String store,
    String id,
    Map<String, dynamic> data, {
    String? searchText,
  }) async {
    final txn = _db.transaction(store, idbModeReadWrite);
    final objectStore = txn.objectStore(store);
    final record = Map<String, dynamic>.from(data);
    record['_id'] = id;
    if (searchText != null) {
      record['_searchText'] = searchText.toLowerCase();
    }
    await objectStore.put(record, id);
    await txn.completed;
  }

  @override
  Future<Map<String, dynamic>?> getRecord(String store, String id) async {
    final txn = _db.transaction(store, idbModeReadOnly);
    final objectStore = txn.objectStore(store);
    final val = await objectStore.getObject(id);
    await txn.completed;
    if (val is! Map) return null;
    final copy = Map<String, dynamic>.from(val);
    copy.remove('_id');
    copy.remove('_searchText');
    return copy;
  }

  @override
  Future<List<Map<String, dynamic>>> listRecords(String store) async {
    final txn = _db.transaction(store, idbModeReadOnly);
    final objectStore = txn.objectStore(store);
    final all = await objectStore.getAll();
    await txn.completed;
    return all.whereType<Map>().map((val) {
      final copy = Map<String, dynamic>.from(val);
      copy.remove('_id');
      copy.remove('_searchText');
      return copy;
    }).toList();
  }

  @override
  Future<void> deleteRecord(String store, String id) async {
    final txn = _db.transaction(store, idbModeReadWrite);
    await txn.objectStore(store).delete(id);
    await txn.completed;
  }

  @override
  Future<void> clearStore(String store) async {
    final txn = _db.transaction(store, idbModeReadWrite);
    await txn.objectStore(store).clear();
    await txn.completed;
  }
}

/// Web IndexedDB storage engine via `idb_shim` with versioned `onUpgradeNeeded`
/// migrations matching the SQLite storage contract.
class IndexedDbStorageEngine implements AppDatabase {
  IndexedDbStorageEngine({this.factory});

  final IdbFactory? factory;
  Database? _db;
  int _schemaVersion = 0;

  @override
  int get schemaVersion => _schemaVersion;

  @override
  bool get isInitialized => _db != null;

  @override
  Future<void> init({int? targetVersion}) async {
    if (isInitialized) return;
    final idbFactory = factory ?? getIdbFactory();
    if (idbFactory == null) {
      throw UnsupportedError(
        'IndexedDB is unavailable in this browser context.',
      );
    }

    final version = targetVersion ?? AppDatabase.currentVersion;
    _db = await idbFactory.open(
      'deadlinesnap_db',
      version: version,
      onUpgradeNeeded: (VersionChangeEvent event) {
        final db = event.database;
        final oldVer = event.oldVersion;
        if (oldVer < 1) {
          for (final store in StorageStores.v1Stores) {
            if (!db.objectStoreNames.contains(store)) {
              db.createObjectStore(store);
            }
          }
        }
        if (oldVer < 2 && version >= 2) {
          for (final store in [
            StorageStores.aiCache,
            StorageStores.notificationLogs,
          ]) {
            if (!db.objectStoreNames.contains(store)) {
              db.createObjectStore(store);
            }
          }
        }
      },
    );
    _schemaVersion = _db!.version;
  }

  Database get _requireDb {
    final db = _db;
    if (db == null) {
      throw StateError('IndexedDbStorageEngine is not initialized.');
    }
    return db;
  }

  @override
  Future<void> putRecord(
    String store,
    String id,
    Map<String, dynamic> data, {
    String? searchText,
  }) => _IdbTx(_requireDb).putRecord(store, id, data, searchText: searchText);

  @override
  Future<Map<String, dynamic>?> getRecord(String store, String id) =>
      _IdbTx(_requireDb).getRecord(store, id);

  @override
  Future<List<Map<String, dynamic>>> listRecords(String store) =>
      _IdbTx(_requireDb).listRecords(store);

  @override
  Future<void> deleteRecord(String store, String id) =>
      _IdbTx(_requireDb).deleteRecord(store, id);

  @override
  Future<void> clearStore(String store) => _IdbTx(_requireDb).clearStore(store);

  @override
  Future<void> runInTransaction(
    Future<void> Function(AppDatabaseTx tx) action,
  ) async {
    // Snapshot affected stores for compensating rollback if action throws
    final backupBefore = await exportBackup();
    try {
      await action(_IdbTx(_requireDb));
    } catch (_) {
      await importBackup(backupBefore);
      rethrow;
    }
  }

  @override
  Future<List<SearchHit>> searchAll(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final hits = <SearchHit>[];
    for (final store in StorageStores.allStores) {
      final txn = _requireDb.transaction(store, idbModeReadOnly);
      final rawList = await txn.objectStore(store).getAll();
      await txn.completed;
      for (final raw in rawList.whereType<Map>()) {
        final searchBody = (raw['_searchText'] ?? '').toString().toLowerCase();
        final title =
            (raw['title'] ?? raw['name'] ?? raw['code'] ?? raw['_id'] ?? '')
                .toString();
        if (title.toLowerCase().contains(q) || searchBody.contains(q)) {
          hits.add(
            SearchHit(
              store: store,
              id: (raw['_id'] ?? raw['id'] ?? '').toString(),
              title: title,
              snippet: searchBody.length > 140
                  ? '${searchBody.substring(0, 140)}...'
                  : searchBody,
            ),
          );
          if (hits.length >= 80) return hits;
        }
      }
    }
    return hits;
  }

  @override
  Future<Map<String, dynamic>> exportBackup() async {
    final collections = <String, List<Map<String, dynamic>>>{};
    for (final store in StorageStores.allStores) {
      if (_requireDb.objectStoreNames.contains(store)) {
        collections[store] = await listRecords(store);
      }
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
    for (final store in StorageStores.allStores) {
      if (_requireDb.objectStoreNames.contains(store)) {
        await clearStore(store);
      }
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
        await putRecord(
          store,
          id,
          map,
          searchText: isSearchable
              ? map.values.whereType<String>().join(' ')
              : null,
        );
      }
    }
  }

  @override
  Future<void> clearAllData() async {
    for (final store in StorageStores.allStores) {
      if (_requireDb.objectStoreNames.contains(store)) {
        await clearStore(store);
      }
    }
  }

  @override
  Future<void> close() async {
    _db?.close();
    _db = null;
  }
}
