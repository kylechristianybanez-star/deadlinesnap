import 'app_database.dart';
import 'sqlite_storage_engine.dart';

AppDatabase createDatabaseImpl() => SqliteStorageEngine();
