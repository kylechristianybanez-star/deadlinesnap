import 'app_database.dart';
import 'storage_factory_stub.dart'
    if (dart.library.io) 'storage_factory_io.dart'
    if (dart.library.js_interop) 'storage_factory_web.dart';

AppDatabase createPlatformDatabase() => createDatabaseImpl();
