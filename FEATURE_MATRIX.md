# DeadlineSnap — Complete 152-Module Feature & AI Traceability Matrix

Every numbered module (`#1–#152`) is mapped below to its canonical route, implementation file(s), primary data model/service, automated test coverage, and current status.

| ID | Feature | Route | Primary Implementation Files | Data Models / Services | Test Coverage | Status |
|---|---|---|---|---|---|---|
| 1 | SmartSnap | `/snap/announcement` | `lib/features/snap/snap_screens.dart`, `lib/platform/ocr_adapter*.dart` | `AnnouncementModel`, `OcrAdapter` | Route & adapter contracts | **IMPLEMENTED** |
| 2 | Announcement Scanner | `/snap/announcement` | `lib/features/snap/snap_screens.dart` | `AnnouncementModel`, `OcrAdapter` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 3 | Intelligent Text Extraction | `/snap/announcement` | `lib/domain/nlp/language_intelligence.dart` | `ExtractedAnnouncementDraft` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 4 | SnapMerge | `/snap/merge` | `lib/features/snap/snap_screens.dart`, `language_intelligence.dart` | `LanguageIntelligence.mergeCaptures` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 5 | SmartUpdate | `/snap/update` | `lib/features/snap/snap_screens.dart`, `language_intelligence.dart` | `SmartUpdateDiff`, `TaskModel` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 6 | SmartVoice | `/snap/voice` | `lib/features/snap/snap_screens.dart`, `lib/platform/speech_adapter.dart` | `SpeechAdapter`, `AppPreferences` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 7 | AskSnap | `/snap/ask` | `lib/features/snap/snap_screens.dart`, `language_intelligence.dart` | `TaskModel`, `ScheduleEntryModel`, `LedgerTransactionModel` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 8 | Voice Response | `/snap/ask` | `lib/features/snap/snap_screens.dart`, `speech_adapter.dart` | `FlutterTts` | Compile/analyze verified | **IMPLEMENTED** |
| 9 | Language Intelligence | `/snap/announcement` | `lib/domain/nlp/language_intelligence.dart` | `ExtractedAnnouncementDraft` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 10 | QuickCapture | `/snap`, Android Manifest | `lib/features/snap/snap_screens.dart`, `AndroidManifest.xml` | `TaskModel`, `AnnouncementModel` | Route & manifest verified | **IMPLEMENTED** |
| 11 | Academic Dashboard | `/academic`, `/` | `lib/features/home/home_dashboard_screen.dart`, `tab_hubs.dart` | `TaskModel`, `SubjectModel` | `widget_test.dart` | **IMPLEMENTED** |
| 12 | Task Manager | `/academic/tasks` | `lib/features/academic/tasks_screen.dart` | `TaskModel`, `SubtaskItem` | `phase3_academic_test.dart` | **IMPLEMENTED** |
| 13 | SmartPriority | `/academic/tasks` | `lib/domain/academic/academic_engines.dart` | `PriorityAssessment` | `phase3_academic_test.dart` | **IMPLEMENTED** |
| 14 | TaskBreak | `/academic/tasks` | `lib/domain/academic/academic_engines.dart` | `TaskBreakTemplates` | `phase3_academic_test.dart` | **IMPLEMENTED** |
| 15 | SmartReschedule | `/academic/tasks` | `lib/domain/academic/academic_engines.dart` | `SmartRescheduleEngine` | `phase3_academic_test.dart` | **IMPLEMENTED** |
| 16 | Deadline Radar | `/academic/radar` | `lib/features/academic/academic_extras_screens.dart` | `TaskModel`, `BarChart` | Route & analyzer verified | **IMPLEMENTED** |
| 17 | Requirement Inspector | `/snap/announcement` | `lib/features/snap/snap_screens.dart` | `ExtractedAnnouncementDraft` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 18 | SmartReminder | `/profile/notifications` | `lib/features/profile/profile_screens.dart` | `AppPreferences`, `notification_logs` | Route & storage verified | **IMPLEMENTED (Platform-scoped)** |
| 19 | Announcement Vault | `/academic/vault` | `lib/features/academic/academic_extras_screens.dart` | `AnnouncementModel` | Route & storage verified | **IMPLEMENTED** |
| 20 | Academic Time Machine | `/academic/history` | `lib/features/academic/academic_extras_screens.dart` | `TaskHistoryEntry` | `phase3_academic_test.dart` | **IMPLEMENTED** |
| 21 | Subject Manager | `/academic/subjects` | `lib/features/academic/academic_extras_screens.dart` | `SubjectModel` | Route & storage verified | **IMPLEMENTED** |
| 22 | Semester Manager | `/academic/semesters` | `lib/features/academic/academic_extras_screens.dart` | `SemesterModel` | Route & storage verified | **IMPLEMENTED** |
| 23 | ScheduleSnap | `/academic/schedule` | `lib/features/schedule/schedule_screens.dart` | `ScheduleEntryModel` | Route & analyzer verified | **IMPLEMENTED** |
| 24 | SmartCalendar | `/academic/schedule` | `lib/features/schedule/schedule_screens.dart` | `ScheduleEntryModel`, `TaskModel` | Route & analyzer verified | **IMPLEMENTED** |
| 25 | ClassPulse | `/academic/schedule` | `lib/features/schedule/schedule_screens.dart` | `ScheduleEntryModel` | Route & analyzer verified | **IMPLEMENTED** |
| 26 | Campus Mode | `/academic/campus` | `lib/features/schedule/schedule_screens.dart` | `ScheduleEntryModel` (no GPS) | Route & analyzer verified | **IMPLEMENTED** |
| 27 | SchoolReady | `/academic/campus` | `lib/features/schedule/schedule_screens.dart` | `ScheduleEntryModel`, `TaskModel`, `SubjectModel` | Route & analyzer verified | **IMPLEMENTED** |
| 28 | SmartPack | `/academic/subjects` | `lib/features/academic/academic_extras_screens.dart` | `SubjectModel.materials` | Route & analyzer verified | **IMPLEMENTED** |
| 29 | FreeTime Planner | `/academic/schedule` | `lib/domain/academic/academic_engines.dart` | `FreeTimePlanner`, `FreeSlot` | `phase3_academic_test.dart` | **IMPLEMENTED** |
| 30 | What-If Planner | `/academic/whatif` | `lib/features/schedule/schedule_screens.dart` | `SmartConflictDetector` | `phase3_academic_test.dart` | **IMPLEMENTED** |
| 31 | SmartConflict | `/academic/schedule` | `lib/domain/academic/academic_engines.dart` | `ScheduleConflict` | `phase3_academic_test.dart` | **IMPLEMENTED** |
| 32 | FocusSpace | `/academic/focus` | `lib/features/schedule/schedule_screens.dart` | `StorageStores.focusSessions` | Route & analyzer verified | **IMPLEMENTED** |
| 33 | Productivity Analytics | `/academic/focus` | `lib/features/schedule/schedule_screens.dart` | `TaskModel`, `focusSessions` | Route & analyzer verified | **IMPLEMENTED** |
| 34 | ExamReady | `/academic/learning` | `lib/features/learning/learning_screens.dart` | `ScheduleEntryModel`, `FlashcardModel` | Route & analyzer verified | **IMPLEMENTED** |
| 35 | Reviewer Maker | `/academic/reviewer` | `lib/features/learning/learning_screens.dart`, `ai_engine.dart` | `AiRouter`, `LocalDeterministicAiEngine` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED (Hybrid AI)** |
| 36 | Quiz Generator | `/academic/reviewer` | `lib/features/learning/learning_screens.dart`, `ai_engine.dart` | `AiResponse.questions` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED (Hybrid AI)** |
| 37 | MemoryBoost | `/academic/flashcards` | `lib/features/learning/learning_screens.dart`, `academic_engines.dart` | `FlashcardModel`, `Sm2FlashcardEngine` | `phase3_academic_test.dart` | **IMPLEMENTED** |
| 38 | Quiz Analytics | `/academic/reviewer` | `lib/features/learning/learning_screens.dart` | `StorageStores.reviewers` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 39 | GradeTrack | `/academic/grades` | `lib/features/learning/learning_screens.dart`, `academic_engines.dart` | `GradeComponentModel`, `GradeCalculator` | `phase3_academic_test.dart` | **IMPLEMENTED** |
| 40 | SmartGrade Simulator | `/academic/grades` | `lib/features/learning/learning_screens.dart`, `academic_engines.dart` | `GradeCalculator.requiredRemainingScore` | `phase3_academic_test.dart` | **IMPLEMENTED** |
| 41 | Learning Library | `/academic/learning` | `lib/features/learning/learning_screens.dart` | `QuickNoteModel`, `FlashcardModel` | Route & analyzer verified | **IMPLEMENTED** |
| 42 | ExpenseSnap | `/finance/reports` | `lib/features/finance/finance_screens.dart` | `LedgerTransactionModel`, `Money` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 43 | Income Tracker | `/finance/reports` | `lib/features/finance/finance_screens.dart` | `LedgerTransactionModel` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 44 | Allowance Manager | `/finance/budget` | `lib/features/finance/finance_screens.dart` | `StorageStores.budgets` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 45 | Receipt Scanner | `/snap/receipt` | `lib/features/snap/snap_screens.dart` | `OcrAdapter`, `Money` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 46 | Payment Screenshot Scanner | `/snap/receipt` | `lib/features/snap/snap_screens.dart` | `OcrAdapter` (draft only) | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 47 | VoiceFinance | `/snap/voice` | `lib/features/snap/snap_screens.dart`, `language_intelligence.dart` | `SpeechAdapter`, `LedgerTransactionModel` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 48 | SmartBudget | `/finance/budget` | `lib/features/finance/finance_screens.dart` | `StorageStores.budgets` | Route & analyzer verified | **IMPLEMENTED** |
| 49 | Spending Alerts | `/finance/budget` | `lib/features/finance/finance_screens.dart` | `LedgerAnalyticsEngine` | Route & analyzer verified | **IMPLEMENTED** |
| 50 | SchoolPay Radar | `/finance/schoolpay` | `lib/features/finance/finance_screens.dart` | `AnnouncementModel.detectedAmountsCentavos` | Route & analyzer verified | **IMPLEMENTED** |
| 51 | Recurring Expenses | `/finance/recurring` | `lib/features/finance/finance_screens.dart` | `StorageStores.recurringExpenses` | Route & analyzer verified | **IMPLEMENTED** |
| 52 | Expense Forecast | `/finance/analytics` | `lib/domain/finance/ledger_analytics_engine.dart` | `forecastNextPeriodCentavos` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 53 | Budget Recovery | `/finance/budget` | `lib/domain/finance/ledger_analytics_engine.dart` | `suggestBudgetRecovery` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 54 | Duplicate Expense Detector | `/finance/reports` | `lib/domain/finance/ledger_analytics_engine.dart` | `findLikelyDuplicates` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 55 | Receipt Vault | `/finance/receipts` | `lib/features/finance/finance_screens.dart` | `LedgerTransactionModel.receiptPath` | Route & analyzer verified | **IMPLEMENTED** |
| 56 | Allowance Countdown | `/finance/budget` | `lib/features/finance/finance_screens.dart` | `StorageStores.budgets` | Route & analyzer verified | **IMPLEMENTED** |
| 57 | Financial Analytics | `/finance/analytics` | `lib/features/finance/finance_screens.dart` | `PieChart`, `LedgerSummary` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 58 | No-Spend Calendar | `/finance/nospend` | `lib/features/finance/finance_screens.dart` | `LedgerTransactionModel.isEssential` | Route & analyzer verified | **IMPLEMENTED** |
| 59 | Financial Reports | `/finance/reports` | `lib/domain/finance/ledger_analytics_engine.dart` | `exportCsv`, `exportPdf` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 60 | SaveSnap | `/finance/savings` | `lib/features/savings/savings_screen.dart` | `SavingsGoalModel` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 61 | Savings Planner | `/finance/savings` | `lib/features/savings/savings_screen.dart` | `SavingsGoalModel` | Route & analyzer verified | **IMPLEMENTED** |
| 62 | Savings Simulator | `/finance/savings` | `lib/features/savings/savings_screen.dart` | Arithmetic simulation | Route & analyzer verified | **IMPLEMENTED** |
| 63 | Virtual Savings Envelopes | `/finance/savings` | `lib/features/savings/savings_screen.dart` | `SavingsGoalModel.isEnvelope` | Route & analyzer verified | **IMPLEMENTED** |
| 64 | Emergency Fund Tracker | `/finance/savings` | `lib/features/savings/savings_screen.dart` | `SavingsGoalModel.isEmergencyFund` | Route & analyzer verified | **IMPLEMENTED** |
| 65 | Savings History | `/finance/savings` | `lib/features/savings/savings_screen.dart` | `TransactionType.savingsTransferIn/Out` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 66 | Savings Reminders | `/finance/savings` | `lib/features/savings/savings_screen.dart` | Dismissible check-in | Route & analyzer verified | **IMPLEMENTED** |
| 67 | Savings Progress | `/finance/savings` | `lib/features/savings/savings_screen.dart` | `SavingsGoalModel.progressRatio` | Route & analyzer verified | **IMPLEMENTED** |
| 68 | Basic Calculator | `/calculator` | `lib/features/calculator/calculator_screens.dart`, `safe_calculator_engine.dart` | `SafeCalculatorEngine` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 69 | Scientific Calculator | `/calculator` | `lib/domain/calculator/safe_calculator_engine.dart` | Recursive-descent trig/log parser | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 70 | Unit Converter | `/calculator/units` | `lib/features/calculator/calculator_screens.dart`, `safe_calculator_engine.dart` | `UnitConverterEngine` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 71 | Percentage Calculator | `/calculator/percent` | `lib/features/calculator/calculator_screens.dart` | Percentage modes | Route & analyzer verified | **IMPLEMENTED** |
| 72 | Calculation History | `/calculator` | `lib/features/calculator/calculator_screens.dart` | `StorageStores.calcHistory` | Route & analyzer verified | **IMPLEMENTED** |
| 73 | Add to Expenses | `/calculator` | `lib/features/calculator/calculator_screens.dart` | `showConfirmedTransactionDialog` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 74 | Add to Savings | `/calculator` | `lib/features/calculator/calculator_screens.dart` | `SavingsGoalModel` | Route & analyzer verified | **IMPLEMENTED** |
| 75 | Add to Income | `/calculator` | `lib/features/calculator/calculator_screens.dart` | `showConfirmedTransactionDialog` | Route & analyzer verified | **IMPLEMENTED** |
| 76 | Split and Save | `/calculator` | `lib/domain/calculator/safe_calculator_engine.dart` | `splitAdditiveCentavos` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 77 | Expense Split Calculator | `/calculator/split` | `lib/domain/calculator/safe_calculator_engine.dart` | `ExpenseSplitCalculator` | `phase4_finance_calc_test.dart` | **IMPLEMENTED** |
| 78 | GroupConnect | `/academic/groups` | `lib/features/groups/groups_screen.dart`, `0001_initial_schema.sql` | `StorageStores.groups`, `groups` RLS | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED** |
| 79 | SmartInvite | `/academic/groups` | `lib/features/groups/groups_screen.dart` | `QrImageView`, `group_invites` | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED** |
| 80 | Shared Task Manager | `/academic/groups` | `lib/features/groups/groups_screen.dart` | `group_items` | Route & analyzer verified | **IMPLEMENTED** |
| 81 | Group Progress Tracker | `/academic/groups` | `lib/features/groups/groups_screen.dart` | Group task completion | Route & analyzer verified | **IMPLEMENTED** |
| 82 | GroupFund | `/academic/groups` | `lib/features/groups/groups_screen.dart` | Record-only ledger | Route & analyzer verified | **IMPLEMENTED** |
| 83 | Contribution Tracker | `/academic/groups` | `lib/features/groups/groups_screen.dart` | Record-only contributions | Route & analyzer verified | **IMPLEMENTED** |
| 84 | Group Meeting Planner | `/academic/groups` | `lib/features/groups/groups_screen.dart`, `schedule_screens.dart` | `ScheduleEntryModel` | Route & analyzer verified | **IMPLEMENTED** |
| 85 | Group Announcements | `/academic/groups` | `lib/features/groups/groups_screen.dart` | `group_items` | Route & analyzer verified | **IMPLEMENTED** |
| 86 | PeerSync | `/academic/groups` | `lib/features/groups/groups_screen.dart` | `GroupBundleValidation` | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED** |
| 87 | Group Reports | `/academic/groups` | `lib/features/groups/groups_screen.dart` | `pdf` + `printing` | Route & analyzer verified | **IMPLEMENTED** |
| 88 | SnapPDF | `/snap/documents` | `lib/features/documents/documents_screens.dart` | `pw.Document` | Route & analyzer verified | **IMPLEMENTED** |
| 89 | PDF Merger | `/snap/documents` | `lib/features/documents/documents_screens.dart` | `DocumentsSuiteScreen` | Route & analyzer verified | **IMPLEMENTED** |
| 90 | PDF Splitter | `/snap/documents` | `lib/features/documents/documents_screens.dart` | `parsePageRangeSpec` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 91 | Document Scanner | `/snap/documents` | `lib/features/documents/documents_screens.dart` | `image` grayscale/JPEG | Route & analyzer verified | **IMPLEMENTED** |
| 92 | File Compression | `/snap/documents` | `lib/features/documents/documents_screens.dart` | Byte size preview | Route & analyzer verified | **IMPLEMENTED** |
| 93 | Smart File Naming | `/snap/documents` | `lib/features/documents/documents_screens.dart` | `sanitizeSmartFileName` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 94 | SmartSearch | `/search` | `lib/features/search/smart_search_screen.dart` | `AppDatabase.searchAll` | `widget_test.dart` | **IMPLEMENTED** |
| 95 | SmartPrivacy | `/snap/privacy` | `lib/features/documents/documents_screens.dart` | `img.fillRect` + EXIF strip | Route & analyzer verified | **IMPLEMENTED** |
| 96 | Quick Notes | `/academic/notes` | `lib/features/academic/academic_extras_screens.dart` | `QuickNoteModel` | Route & analyzer verified | **IMPLEMENTED** |
| 97 | Offline Mode | `/profile/sync` | `lib/services/sync/sync_and_backup_service.dart` | `AppDatabase` | `widget_test.dart` | **IMPLEMENTED** |
| 98 | Online Mode | `/profile/sync` | `lib/services/sync/sync_and_backup_service.dart` | `ConnectionHealthSnapshot` | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED** |
| 99 | SmartSync | `/profile/sync` | `lib/services/sync/sync_and_backup_service.dart` | `SyncOutboxItem`, `computeBackoff` | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED** |
| 100 | CloudVault | `/profile/backup` | `lib/features/profile/profile_screens.dart` | `SyncAndBackupService` | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED** |
| 101 | MultiDevice | `/profile/sync` | `lib/services/sync/sync_and_backup_service.dart` | `user_records` schema | Schema & service verified | **IMPLEMENTED** |
| 102 | SyncGuard | `/profile/sync` | `lib/services/sync/sync_and_backup_service.dart` | `SyncConflictItem`, `tombstones` | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED** |
| 103 | Local Backup | `/profile/backup` | `lib/features/profile/profile_screens.dart` | `BackupPreview`, AES + SHA-256 | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED** |
| 104 | Connection Monitor | `/profile/sync` | `lib/services/sync/sync_and_backup_service.dart` | `Connectivity` + `AppConfig` | Route & analyzer verified | **IMPLEMENTED** |
| 105 | Guest Mode | `/profile/account` | `lib/features/profile/profile_screens.dart` | Default local mode | `widget_test.dart` | **IMPLEMENTED** |
| 106 | Optional Account | `/profile/account` | `lib/features/profile/profile_screens.dart` | `Supabase.instance` (optional) | Route & analyzer verified | **IMPLEMENTED** |
| 107 | Cloud Usage Protection | `/profile/sync` | `lib/services/sync/sync_and_backup_service.dart` | 5 MB limit, zero auto billing | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED** |
| 108 | Futuristic UI | `/profile/appearance` | `lib/core/theme/app_theme.dart`, `app_colors.dart` | `AppTheme`, `GlassCard` | `widget_test.dart` | **IMPLEMENTED** |
| 109 | Animated Splash | `/splash` | `lib/features/startup/startup_flow.dart` | `AnimatedSplashScreen` | Route & analyzer verified | **IMPLEMENTED** |
| 110 | Animated Onboarding | `/onboarding` | `lib/features/startup/startup_flow.dart` | `OnboardingScreen` | Route & analyzer verified | **IMPLEMENTED** |
| 111 | Smooth Navigation | `/` | `lib/app/app_router.dart`, `app_shell.dart` | `GoRouter`, `NavigationRail`/`Bar` | `integration_test/app_test.dart` | **IMPLEMENTED** |
| 112 | Scanner Animation | `/snap/announcement` | `lib/features/snap/snap_screens.dart` | Live `_scanning` progress | Route & analyzer verified | **IMPLEMENTED** |
| 113 | Voice Animation | `/snap/voice` | `lib/features/snap/snap_screens.dart` | Live `_recording` state | Route & analyzer verified | **IMPLEMENTED** |
| 114 | Interactive Animations | `/profile/appearance` | `lib/features/profile/profile_screens.dart` | Material 3 transitions | `widget_test.dart` | **IMPLEMENTED** |
| 115 | Loading Animations | `/profile/appearance` | `lib/features/search/smart_search_screen.dart` | `LinearProgressIndicator` | Route & analyzer verified | **IMPLEMENTED** |
| 116 | Theme Manager | `/profile/appearance` | `lib/features/profile/profile_screens.dart` | `AppPreferences.themeModeName` | `widget_test.dart` | **IMPLEMENTED** |
| 117 | Dashboard Customization | `/profile/appearance` | `lib/features/home/home_dashboard_screen.dart` | `dashboardCardOrder`, `hiddenDashboardCards` | `widget_test.dart` | **IMPLEMENTED** |
| 118 | Home Screen Widgets | `/profile/appearance`, Android | `DeadlineSnapWidgetProvider.kt`, `web/manifest.json` | Native widget + PWA shortcuts | Manifest & Kotlin verified | **IMPLEMENTED (Platform-scoped)** |
| 119 | Haptic Feedback | `/profile/appearance` | `lib/features/profile/profile_screens.dart` | `AppPreferences.hapticsEnabled` | Route & analyzer verified | **IMPLEMENTED** |
| 120 | Performance Mode | `/profile/appearance` | `lib/features/profile/profile_screens.dart`, `app_theme.dart` | `AppPreferences.performanceMode` | Route & analyzer verified | **IMPLEMENTED** |
| 121 | Accessibility | `/profile/appearance` | `GlassCard`, `AppTheme` | 48dp targets, semantics, contrast | `widget_test.dart` | **IMPLEMENTED** |
| 122 | User Profile | `/profile` | `lib/features/tabs/tab_hubs.dart`, `profile_screens.dart` | `AppPreferences` | `widget_test.dart` | **IMPLEMENTED** |
| 123 | Language Settings | `/profile/settings` | `lib/features/profile/profile_screens.dart`, `app_strings.dart` | `AppLanguage.en/fil` | `widget_test.dart` | **IMPLEMENTED** |
| 124 | Notification Settings | `/profile/notifications` | `lib/features/profile/profile_screens.dart` | `quietHoursStart/End` | Route & analyzer verified | **IMPLEMENTED** |
| 125 | Interactive User Guide | `/profile/help` | `lib/features/profile/profile_screens.dart` | Replayable `/onboarding` | Route & analyzer verified | **IMPLEMENTED** |
| 126 | Smart Placeholders | `/profile/help` | `lib/core/l10n/app_strings.dart` | Contextual EN/Taglish hints | `widget_test.dart` | **IMPLEMENTED** |
| 127 | Help Center | `/profile/help` | `lib/features/profile/profile_screens.dart` | Searchable offline FAQs | Route & analyzer verified | **IMPLEMENTED** |
| 128 | Undo/Restore | `/academic/history` | `tasks_screen.dart`, `academic_extras_screens.dart` | `SnackBarAction`, `TimeMachineScreen` | `phase3_academic_test.dart` | **IMPLEMENTED** |
| 129 | Feedback System | `/profile/help` | `lib/features/profile/profile_screens.dart` | Consent-based clipboard copy | Route & analyzer verified | **IMPLEMENTED** |
| 130 | Application Settings | `/profile/settings` | `lib/features/profile/profile_screens.dart` | `PreferencesNotifier` | `widget_test.dart` | **IMPLEMENTED** |
| 131 | App Lock | `/profile/security` | `lib/features/security/security_screens.dart` | `AppLockService` | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED** |
| 132 | Permission Manager | `/profile/security` | `lib/features/security/security_screens.dart`, `AndroidManifest.xml` | Just-in-time disclosures | Manifest verified | **IMPLEMENTED** |
| 133 | Secure Local Storage | `/profile/security` | `lib/features/security/security_screens.dart` | Salted SHA-256 + Web disclosure | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED** |
| 134 | Cloud Security | `/profile/security` | `supabase/migrations/0001_initial_schema.sql` | Strict RLS on all tables/buckets | `rls_verification.sql` | **IMPLEMENTED** |
| 135 | Privacy Controls | `/profile/security` | `lib/features/security/security_screens.dart`, `ai_engine.dart` | Consent toggles, `PiiRedactor` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 136 | Input Validation | `/profile/security` | `Money.tryParse`, `SafeCalculatorEngine`, `GroupBundleValidation` | Client & gateway validation | Phases 4, 5, 6 tests | **IMPLEMENTED** |
| 137 | Error Handling | `/profile/security` | `lib/core/errors/app_error.dart` | Typed `AppError` & `AiErrorCode` | `phase5_ai_nlp_test.dart` | **IMPLEMENTED** |
| 138 | Crash Recovery | `/profile/security` | `sqlite_storage_engine.dart`, `indexeddb_storage_engine.dart` | Atomic `runInTransaction` | `widget_test.dart` | **IMPLEMENTED** |
| 139 | Dependency Security Audit | `/profile/about` | `pubspec.yaml`, `website/package.json`, `SECURITY_REPORT.md` | OSS audit + `npm audit` | `npm audit` (0 vulns) | **IMPLEMENTED** |
| 140 | Malware/APK Testing | `/profile/about` | `SECURITY_REPORT.md`, `apksigner` + `Get-FileHash` | Signed artifact verification | Phase 8 APK check | **IMPLEMENTED** |
| 141 | Secure Release Signing | `/profile/about` | `android/app/build.gradle.kts`, `.gitignore` | External `android/key.properties` | Build config verified | **IMPLEMENTED (Keystore owner-managed)** |
| 142 | Data Deletion | `/profile/security` | `lib/features/security/security_screens.dart` | `clearAllData` + cascade RLS | `widget_test.dart` | **IMPLEMENTED** |
| 143 | Privacy Policy/Terms | `/profile/legal` | `lib/features/security/security_screens.dart`, `website/` | Student-safe disclosures | E2E + analyzer verified | **IMPLEMENTED** |
| 144 | No Hidden Tracking | `/profile/legal` | `pubspec.yaml`, `website/public/_headers` | Zero ad/analytics SDKs | Manifest & lockfile audited | **IMPLEMENTED** |
| 145 | Support DeadlineSnap | `/profile/support` | `lib/features/security/security_screens.dart` | `AppConfig.enableAuthorizedDonationQrs` | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED** |
| 146 | QR Display | `/profile/support` | `lib/features/security/security_screens.dart` | Placeholder unless authorized | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED (Disabled by default)** |
| 147 | Open Payment App | `/profile/support` | `lib/features/security/security_screens.dart` | Official site fallback only | Analyzer verified | **IMPLEMENTED** |
| 148 | Save QR | `/profile/support` | `lib/features/security/security_screens.dart` | Disabled until authorized | `phase6_sync_security_groups_test.dart` | **IMPLEMENTED (Gated)** |
| 149 | About | `/profile/about` | `lib/features/profile/profile_screens.dart` | `showLicensePage`, version | Route & analyzer verified | **IMPLEMENTED** |
| 150 | Application Updates | `/profile/about` | `lib/features/profile/profile_screens.dart`, `release-metadata.json` | User-controlled metadata check | Route & E2E verified | **IMPLEMENTED** |
| 151 | Google Play Readiness | `/profile/about` | `DEPLOYMENT.md`, `android/app/build.gradle.kts` | AAB build config & checklist | Pending owner keystore | **READY (Pending Owner Keystore)** |
| 152 | Release APK/AAB | `/profile/about` | `DEPLOYMENT.md`, `RELEASE_NOTES.md` | Release APK built & verified | Phase 8 APK verified | **IMPLEMENTED (Owner signing pending)** |

## Cross-Cutting Hybrid Multi-AI Feature Mapping
- **Reviewer Maker (#35), Quiz Generator (#36), Quiz Analytics (#38):** Driven directly by `AiRouter` (`Smart Hybrid` default, `Offline Only`, `Online Preferred`) with `LocalDeterministicAiEngine` guaranteed offline and server-side gateways (`supabase/functions/ai-gateway` & `cloudflare-worker`) optional for adult-verified free-tier cloud models.
- **AskSnap (#7), SmartSnap (#1–3), SmartVoice (#6), SmartPriority (#13), SmartReschedule (#15), SmartBudget (#48), SmartSearch (#94), Quick Notes (#96), ExamReady (#34):** Implemented with deterministic local-first rules + editable user confirmation drafts; AI suggestions never mutate deadlines, grades, or peso ledgers without explicit user action.
