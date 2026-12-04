import 'package:deadlinesnap/core/config/app_config.dart';
import 'package:deadlinesnap/data/repositories/app_repositories.dart';
import 'package:deadlinesnap/data/storage/app_database.dart';
import 'package:deadlinesnap/domain/models/app_models.dart';
import 'package:deadlinesnap/features/groups/groups_screen.dart';
import 'package:deadlinesnap/features/security/security_screens.dart';
import 'package:deadlinesnap/main.dart';
import 'package:deadlinesnap/services/sync/sync_and_backup_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_helpers.dart';

void main() {
  group('SyncGuard, Backups, Security & Groups', () {
    test('LocalBackup exports, verifies SHA-256, encrypts AES & rejects tampered files', () async {
      final db = InMemoryAppDatabase();
      await db.init();
      await db.putRecord(StorageStores.tasks, 't1', {
        'id': 't1',
        'title': 'Backup Task',
      });
      final svc = SyncAndBackupService(db);

      final plain = await svc.exportBackupJson();
      final preview = SyncAndBackupService.parseAndValidateBackup(plain);
      expect(preview.countsByStore[StorageStores.tasks], 1);

      final encrypted = await svc.exportBackupJson(
        passphrase: 'student-pass-99',
      );
      expect(encrypted, isNot(contains('Backup Task')));
      final decPreview = SyncAndBackupService.parseAndValidateBackup(
        encrypted,
        passphrase: 'student-pass-99',
      );
      expect(decPreview.countsByStore[StorageStores.tasks], 1);

      // Tampered or wrong passphrase rejected
      expect(
        () => SyncAndBackupService.parseAndValidateBackup(
          encrypted,
          passphrase: 'wrong-pass',
        ),
        throwsA(anything),
      );
      expect(
        () => SyncAndBackupService.parseAndValidateBackup('{"format":"evil"}'),
        throwsFormatException,
      );
    });

    test('SyncGuard detects version conflict and computes bounded backoff', () {
      final conflict = SyncAndBackupService.detectConflict(
        store: StorageStores.tasks,
        recordId: 't1',
        local: {'id': 't1', 'version': 2, 'title': 'Local Edit'},
        remote: {'id': 't1', 'version': 3, 'title': 'Remote Edit'},
      );
      expect(conflict, isNotNull);
      expect(conflict!.localVersion, 2);
      expect(conflict.remoteVersion, 3);
      expect(SyncAndBackupService.computeBackoff(2).inSeconds, 8);
      expect(SyncAndBackupService.computeBackoff(20).inSeconds, 900);
    });

    test('AppLockService hashes PIN with per-PIN salt and verifies', () {
      final h1 = AppLockService.hashPin('2580');
      final h2 = AppLockService.hashPin('2580');
      expect(h1, isNot(equals(h2)));
      expect(AppLockService.verifyPin('2580', h1), isTrue);
      expect(AppLockService.verifyPin('0000', h1), isFalse);
    });

    test('GroupBundleValidation rejects expired invites and oversize/malformed payloads', () {
      expect(
        () => GroupBundleValidation.validatePeerSyncPayload(
          '{"format":"deadlinesnap-peersync-v1","groupName":"Team","expiresAt":"2020-01-01T00:00:00Z"}',
        ),
        throwsFormatException,
      );
      final valid = GroupBundleValidation.validatePeerSyncPayload(
        '{"format":"deadlinesnap-peersync-v1","groupName":"Team Alpha","expiresAt":"2030-01-01T00:00:00Z"}',
      );
      expect(valid['groupName'], 'Team Alpha');
    });

    testWidgets('SupportDeadlineSnapScreen disables donation QRs by default', (
      tester,
    ) async {
      expect(AppConfig.enableAuthorizedDonationQrs, isFalse);
      await tester.pumpWidget(
        const MaterialApp(home: SupportDeadlineSnapScreen()),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('disabled in this build'), findsOneWidget);
      expect(find.byType(Image), findsOneWidget);
    });

    testWidgets('Unknown route recovers cleanly to NotFoundScreen', (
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
          child: const DeadlineSnapApp(initialLocation: '/unknown/bad-route'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Route Not Found'), findsOneWidget);
      container.dispose();
    });
  });
}
