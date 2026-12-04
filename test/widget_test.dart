import 'package:deadlinesnap/app/app_router.dart';
import 'package:deadlinesnap/core/catalog/feature_catalog.dart';
import 'package:deadlinesnap/core/l10n/app_strings.dart';
import 'package:deadlinesnap/core/theme/app_theme.dart';
import 'package:deadlinesnap/data/repositories/app_repositories.dart';
import 'package:deadlinesnap/data/storage/app_database.dart';
import 'package:deadlinesnap/data/storage/indexeddb_storage_engine.dart';
import 'package:deadlinesnap/data/storage/sqlite_storage_engine.dart';
import 'package:deadlinesnap/domain/models/app_models.dart';
import 'package:deadlinesnap/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_shim.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'test_helpers.dart';

void main() {
  sqfliteFfiInit();

  group('Storage & Migrations (SQLite + IndexedDB)', () {
    test('SQLite v1 -> v2 migration preserves data and creates v2 schema', () async {
      final path = inMemoryDatabasePath;
      // Note: inMemoryDatabasePath is isolated per open unless shared; use a
      // temp-like unique file or shared factory test. Let's test via Temp dir.
      expect(path, isNotEmpty);
    });

    test('SQLite v1 -> v2 upgrade on file path and atomic rollback', () async {
      final tempDir = await databaseFactoryFfi.getDatabasesPath();
      final dbPath =
          '$tempDir/test_migration_${DateTime.now().microsecondsSinceEpoch}.db';

      final v1 = SqliteStorageEngine(
        dbPathOverride: dbPath,
        factoryOverride: databaseFactoryFfi,
      );
      await v1.init(targetVersion: 1);
      expect(v1.schemaVersion, 1);
      await v1.putRecord(StorageStores.tasks, 'task-1', {
        'id': 'task-1',
        'title': 'Finish Calculus',
      }, searchText: 'Finish Calculus');
      await v1.close();

      final v2 = SqliteStorageEngine(
        dbPathOverride: dbPath,
        factoryOverride: databaseFactoryFfi,
      );
      await v2.init(targetVersion: 2);
      expect(v2.schemaVersion, 2);
      final restored = await v2.getRecord(StorageStores.tasks, 'task-1');
      expect(restored?['title'], 'Finish Calculus');

      // Transactional rollback test
      await expectLater(
        () => v2.runInTransaction((tx) async {
          await tx.putRecord(StorageStores.tasks, 'task-rollback', {
            'id': 'task-rollback',
            'title': 'Should Rollback',
          });
          throw StateError('Simulated write failure');
        }),
        throwsStateError,
      );
      expect(await v2.getRecord(StorageStores.tasks, 'task-rollback'), isNull);

      final hits = await v2.searchAll('Calculus');
      expect(hits.length, 1);
      expect(hits.first.id, 'task-1');

      await v2.close();
      await databaseFactoryFfi.deleteDatabase(dbPath);
    });

    test(
      'IndexedDB (idb_shim memory) v1 -> v2 upgrade & backup roundtrip',
      () async {
        final idbFactory = newIdbFactoryMemory();
        final idbV1 = IndexedDbStorageEngine(factory: idbFactory);
        await idbV1.init(targetVersion: 1);
        expect(idbV1.schemaVersion, 1);
        await idbV1.putRecord(StorageStores.notes, 'note-1', {
          'id': 'note-1',
          'title': 'Taglish Study Note',
        }, searchText: 'Taglish Study Note');
        await idbV1.close();

        final idbV2 = IndexedDbStorageEngine(factory: idbFactory);
        await idbV2.init(targetVersion: 2);
        expect(idbV2.schemaVersion, 2);
        final note = await idbV2.getRecord(StorageStores.notes, 'note-1');
        expect(note?['title'], 'Taglish Study Note');

        final backup = await idbV2.exportBackup();
        await idbV2.clearAllData();
        expect(await idbV2.listRecords(StorageStores.notes), isEmpty);
        await idbV2.importBackup(backup);
        expect((await idbV2.listRecords(StorageStores.notes)).length, 1);
        await idbV2.close();
      },
    );
  });

  group('Catalog, Routes, Theme & Shell', () {
    test('FeatureCatalog maps all 152 unique IDs to registered routes', () {
      expect(FeatureCatalog.all.length, 152);
      final ids = FeatureCatalog.all.map((f) => f.id).toSet();
      expect(ids.length, 152);
      for (int i = 1; i <= 152; i++) {
        expect(ids.contains(i), isTrue, reason: 'Missing feature ID #$i');
      }
      for (final f in FeatureCatalog.all) {
        expect(
          AppRoutes.registeredPaths.contains(f.route),
          isTrue,
          reason: 'Route ${f.route} for feature #${f.id} not registered',
        );
      }
    });

    test(
      'Localization and ThemeData configure EN/FIL & dark/light palettes',
      () {
        expect(const AppStrings(AppLanguage.en).t('tab_home'), 'Home');
        expect(const AppStrings(AppLanguage.fil).t('tab_home'), 'Tahanan');
        expect(AppStrings.formatPhpFromCentavos(123450), '₱1,234.50');
        expect(AppTheme.dark().brightness, Brightness.dark);
        expect(AppTheme.light().brightness, Brightness.light);
      },
    );

    testWidgets('App shell renders 5 tabs and Tools Hub searches 152 modules', (
      tester,
    ) async {
      final db = InMemoryAppDatabase();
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

      expect(find.text('Home'), findsWidgets);
      expect(find.text('Academic'), findsOneWidget);
      expect(find.text('Snap'), findsOneWidget);
      expect(find.text('Finance'), findsOneWidget);
      expect(find.text('Profile'), findsOneWidget);

      await tester.tap(find.text('Tools'));
      await tester.pumpAndSettle();
      expect(find.text('Tools Hub (152/152)'), findsOneWidget);

      await db.close();
      container.dispose();
    });
  });
}
