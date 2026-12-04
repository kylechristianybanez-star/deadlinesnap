import 'app_database.dart';
import 'indexeddb_storage_engine.dart';

AppDatabase createDatabaseImpl() => IndexedDbStorageEngine();
