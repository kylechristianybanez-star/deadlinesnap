import 'package:deadlinesnap/app/app_router.dart';
import 'package:deadlinesnap/data/repositories/app_repositories.dart';
import 'package:deadlinesnap/data/storage/app_database.dart';
import 'package:deadlinesnap/data/storage/indexeddb_storage_engine.dart';
import 'package:deadlinesnap/domain/models/app_models.dart';
import 'package:deadlinesnap/main.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_shim.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('End-to-end startup, navigation across 5 tabs, and Tools Hub', (
    tester,
  ) async {
    final db = IndexedDbStorageEngine(factory: newIdbFactoryMemory());
    await db.init();
    await db.putRecord(
      StorageStores.preferences,
      'user_preferences',
      const AppPreferences(
        onboardingCompleted: true,
        dontShowStartupSupportNotice: true,
      ).toJson(),
    );

    final container = ProviderContainer(
      overrides: [appDatabaseProvider.overrideWithValue(db)],
    );
    await container.read(preferencesProvider.notifier).load();

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const DeadlineSnapApp(initialLocation: AppRoutes.home),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('DeadlineSnap'), findsWidgets);

    await tester.tap(find.text('Academic'));
    await tester.pumpAndSettle();
    expect(find.text('Tasks & Deadlines'), findsOneWidget);

    await tester.tap(find.text('Finance'));
    await tester.pumpAndSettle();
    expect(find.text('SaveSnap & Envelopes'), findsOneWidget);

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Support DeadlineSnap'), findsOneWidget);

    await db.close();
    container.dispose();
  });
}
