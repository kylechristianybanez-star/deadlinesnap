import 'package:deadlinesnap/data/storage/app_database.dart';

/// Fast synchronous-backed in-memory AppDatabase for widget tests
/// avoiding FakeAsync timer deadlocks with idb_shim / sqflite isolates.
class InMemoryAppDatabase implements AppDatabase {
  final Map<String, Map<String, Map<String, dynamic>>> _stores = {};
  final Map<String, Map<String, String>> _searchText = {};
  bool _initialized = false;

  @override
  int get schemaVersion => AppDatabase.currentVersion;

  @override
  bool get isInitialized => _initialized;

  @override
  Future<void> init({int? targetVersion}) async {
    _initialized = true;
  }

  @override
  Future<void> putRecord(
    String store,
    String id,
    Map<String, dynamic> data, {
    String? searchText,
  }) async {
    _stores.putIfAbsent(store, () => {})[id] = Map<String, dynamic>.from(data);
    if (searchText != null) {
      _searchText.putIfAbsent(store, () => {})[id] = searchText.toLowerCase();
    }
  }

  @override
  Future<Map<String, dynamic>?> getRecord(String store, String id) async {
    final row = _stores[store]?[id];
    return row == null ? null : Map<String, dynamic>.from(row);
  }

  @override
  Future<List<Map<String, dynamic>>> listRecords(String store) async {
    return (_stores[store]?.values ?? const [])
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  @override
  Future<void> deleteRecord(String store, String id) async {
    _stores[store]?.remove(id);
    _searchText[store]?.remove(id);
  }

  @override
  Future<void> clearStore(String store) async {
    _stores.remove(store);
    _searchText.remove(store);
  }

  @override
  Future<void> runInTransaction(
    Future<void> Function(AppDatabaseTx tx) action,
  ) async {
    final snapshot = await exportBackup();
    try {
      await action(this);
    } catch (_) {
      await importBackup(snapshot);
      rethrow;
    }
  }

  @override
  Future<List<SearchHit>> searchAll(String query) async {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final hits = <SearchHit>[];
    for (final entry in _stores.entries) {
      for (final item in entry.value.entries) {
        final body = _searchText[entry.key]?[item.key] ?? '';
        final title = (item.value['title'] ?? item.value['name'] ?? item.key)
            .toString();
        if (title.toLowerCase().contains(q) || body.contains(q)) {
          hits.add(
            SearchHit(
              store: entry.key,
              id: item.key,
              title: title,
              snippet: body,
            ),
          );
        }
      }
    }
    return hits;
  }

  @override
  Future<Map<String, dynamic>> exportBackup() async {
    final collections = <String, List<Map<String, dynamic>>>{};
    for (final store in StorageStores.allStores) {
      collections[store] = await listRecords(store);
    }
    return {
      'schemaVersion': schemaVersion,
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
      await clearStore(store);
      final items = collections[store];
      if (items == null) continue;
      if (items is! List) {
        throw FormatException('Invalid backup collection: $store');
      }
      for (final item in items) {
        final map = Map<String, dynamic>.from(item as Map);
        final fallbackId = store == StorageStores.preferences
            ? 'user_preferences'
            : 'singleton';
        final id = (map['id'] ?? fallbackId).toString();
        await putRecord(store, id, map);
      }
    }
  }

  @override
  Future<void> clearAllData() async {
    _stores.clear();
    _searchText.clear();
  }

  @override
  Future<void> close() async {
    _initialized = false;
  }
}
