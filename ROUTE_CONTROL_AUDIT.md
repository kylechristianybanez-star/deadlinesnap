# DeadlineSnap — Route Registry & Control Audit

## 1. Registered GoRouter Paths (`lib/app/app_router.dart`)
Every registered route resolves to a dedicated, non-placeholder screen; unknown paths route cleanly to `NotFoundScreen`:
- Startup & Recovery: `/splash`, `/onboarding`, unknown-route `NotFoundScreen`
- 5 Primary Shell Branches:
  1. `/` (`HomeDashboardScreen`)
  2. `/academic` (`TabHubGrid`) + `/academic/tasks`, `/academic/radar`, `/academic/vault`, `/academic/history`, `/academic/subjects`, `/academic/semesters`, `/academic/schedule`, `/academic/campus`, `/academic/whatif`, `/academic/focus`, `/academic/learning`, `/academic/reviewer`, `/academic/flashcards`, `/academic/grades`, `/academic/groups`, `/academic/notes`
  3. `/snap` (`TabHubGrid`) + `/snap/announcement`, `/snap/merge`, `/snap/update`, `/snap/voice`, `/snap/ask`, `/snap/receipt`, `/snap/documents`, `/snap/privacy`
  4. `/finance` (`TabHubGrid`) + `/finance/budget`, `/finance/schoolpay`, `/finance/recurring`, `/finance/receipts`, `/finance/analytics`, `/finance/nospend`, `/finance/reports`, `/finance/savings`
  5. `/profile` (`TabHubGrid`) + `/profile/settings`, `/profile/appearance`, `/profile/notifications`, `/profile/security`, `/profile/backup`, `/profile/sync`, `/profile/account`, `/profile/help`, `/profile/legal`, `/profile/support`, `/profile/about`
- Top-Level Tools: `/calculator`, `/calculator/units`, `/calculator/percent`, `/calculator/split`, `/search`

## 2. Control & Accessibility Audit Summary
- **Placeholder Callbacks:** `0` (`_ModulePlaceholderView` completely removed in Phase 6).
- **Minimum Touch Targets:** Enforced globally in `AppTheme` (`minimumSize: Size(48, 48)` on `FilledButton`, `OutlinedButton`, `TextButton`, `IconButton`).
- **Accessible Labels:** Semantic labels on `GlassCard` action surfaces, `tooltip` on all `IconButton` controls, explicit text labels on navigation destinations.
- **Destructive Action Guards:** Permanent task deletion, local data wipe (`SecurityScreen`), duplicate expenses (`showConfirmedTransactionDialog`), and backup restores (`BackupScreen`) require explicit confirmation dialogs.
- **Input Validation:** `Money.tryParse` (centavo bounds & max 2 decimals), `SafeCalculatorEngine` (syntax/divide-by-zero/domain errors), `parsePageRangeSpec` (valid 1..N ranges), `sanitizeSmartFileName`, `GroupBundleValidation.validatePeerSyncPayload`, and `SyncAndBackupService.parseAndValidateBackup` (SHA-256 + schema version).
