import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../core/theme/app_colors.dart';
import '../features/academic/academic_extras_screens.dart';
import '../features/academic/tasks_screen.dart';
import '../features/calculator/calculator_screens.dart';
import '../features/documents/documents_screens.dart';
import '../features/finance/finance_screens.dart';
import '../features/groups/groups_screen.dart';
import '../features/home/home_dashboard_screen.dart';
import '../features/learning/learning_screens.dart';
import '../features/profile/profile_screens.dart';
import '../features/savings/savings_screen.dart';
import '../features/schedule/schedule_screens.dart';
import '../features/search/smart_search_screen.dart';
import '../features/security/security_screens.dart';
import '../features/snap/snap_screens.dart';
import '../features/startup/not_found_screen.dart';
import '../features/startup/startup_flow.dart';
import '../features/tabs/tab_hubs.dart';
import 'app_shell.dart';

/// Placeholder-free initial route builder; Phases 3-6 replace each module's
/// screen reference directly in this canonical registry.
class AppRoutes {
  const AppRoutes._();

  static const String splash = '/splash';
  static const String onboarding = '/onboarding';
  static const String home = '/';
  static const String academic = '/academic';
  static const String snap = '/snap';
  static const String finance = '/finance';
  static const String profile = '/profile';
  static const String calculator = '/calculator';
  static const String search = '/search';

  static final List<String> registeredPaths = [
    splash,
    onboarding,
    home,
    academic,
    '/academic/tasks',
    '/academic/radar',
    '/academic/vault',
    '/academic/history',
    '/academic/subjects',
    '/academic/semesters',
    '/academic/schedule',
    '/academic/campus',
    '/academic/whatif',
    '/academic/focus',
    '/academic/learning',
    '/academic/reviewer',
    '/academic/flashcards',
    '/academic/grades',
    '/academic/groups',
    '/academic/notes',
    snap,
    '/snap/announcement',
    '/snap/merge',
    '/snap/update',
    '/snap/voice',
    '/snap/ask',
    '/snap/receipt',
    '/snap/documents',
    '/snap/privacy',
    finance,
    '/finance/budget',
    '/finance/schoolpay',
    '/finance/recurring',
    '/finance/receipts',
    '/finance/analytics',
    '/finance/nospend',
    '/finance/reports',
    '/finance/savings',
    calculator,
    '/calculator/units',
    '/calculator/percent',
    '/calculator/split',
    search,
    profile,
    '/profile/settings',
    '/profile/appearance',
    '/profile/notifications',
    '/profile/security',
    '/profile/backup',
    '/profile/sync',
    '/profile/account',
    '/profile/help',
    '/profile/legal',
    '/profile/support',
    '/profile/about',
  ];
}

GoRouter createAppRouter({String initialLocation = AppRoutes.splash}) {
  return GoRouter(
    initialLocation: initialLocation,
    errorBuilder: (context, state) =>
        NotFoundScreen(attemptedLocation: state.uri.toString()),
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (_, _) => const AnimatedSplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (_, _) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.calculator,
        builder: (_, _) => const CalculatorScreen(),
      ),
      GoRoute(
        path: '/calculator/units',
        builder: (_, _) => const UnitConverterScreen(),
      ),
      GoRoute(
        path: '/calculator/percent',
        builder: (_, _) => const PercentageCalculatorScreen(),
      ),
      GoRoute(
        path: '/calculator/split',
        builder: (_, _) => const ExpenseSplitScreen(),
      ),
      GoRoute(
        path: AppRoutes.search,
        builder: (_, _) => const SmartSearchScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            AppShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (_, _) => const HomeDashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.academic,
                builder: (_, _) => const TabHubGrid(
                  title: 'Academic',
                  tiles: [
                    HubMenuTile(
                      title: 'Tasks & Deadlines',
                      subtitle: 'Task Manager, SmartPriority, TaskBreak',
                      icon: Icons.task_alt_rounded,
                      color: AppColors.violet,
                      route: '/academic/tasks',
                    ),
                    HubMenuTile(
                      title: 'Schedule & Calendar',
                      subtitle: 'SmartCalendar, ScheduleSnap, ClassPulse',
                      icon: Icons.calendar_month_rounded,
                      color: AppColors.cyan,
                      route: '/academic/schedule',
                    ),
                    HubMenuTile(
                      title: 'Reviewer & Quizzes',
                      subtitle: 'Hybrid AI Reviewer Maker & Quiz Generator',
                      icon: Icons.menu_book_rounded,
                      color: AppColors.emerald,
                      route: '/academic/reviewer',
                    ),
                    HubMenuTile(
                      title: 'MemoryBoost',
                      subtitle: 'SM-2 Spaced Repetition Flashcards',
                      icon: Icons.style_rounded,
                      color: AppColors.amber,
                      route: '/academic/flashcards',
                    ),
                    HubMenuTile(
                      title: 'GradeTrack & Simulator',
                      subtitle: 'Weighted grades & unofficial target estimator',
                      icon: Icons.grade_rounded,
                      color: AppColors.coral,
                      route: '/academic/grades',
                    ),
                    HubMenuTile(
                      title: 'Groups & PeerSync',
                      subtitle: 'Shared tasks, GroupFund & meetings',
                      icon: Icons.groups_rounded,
                      color: AppColors.cyan,
                      route: '/academic/groups',
                    ),
                    HubMenuTile(
                      title: 'FocusSpace',
                      subtitle: 'Pomodoro timer & productivity analytics',
                      icon: Icons.timer_rounded,
                      color: AppColors.violet,
                      route: '/academic/focus',
                    ),
                    HubMenuTile(
                      title: 'Subjects, Semesters & Notes',
                      subtitle: 'Academic organization & Quick Notes',
                      icon: Icons.folder_copy_rounded,
                      color: AppColors.emerald,
                      route: '/academic/subjects',
                    ),
                  ],
                ),
                routes: [
                  GoRoute(
                    path: 'tasks',
                    builder: (_, _) => const TasksScreen(),
                  ),
                  GoRoute(
                    path: 'radar',
                    builder: (_, _) => const DeadlineRadarScreen(),
                  ),
                  GoRoute(
                    path: 'vault',
                    builder: (_, _) => const AnnouncementVaultScreen(),
                  ),
                  GoRoute(
                    path: 'history',
                    builder: (_, _) => const TimeMachineScreen(),
                  ),
                  GoRoute(
                    path: 'subjects',
                    builder: (_, _) => const SubjectsScreen(),
                  ),
                  GoRoute(
                    path: 'semesters',
                    builder: (_, _) => const SemestersScreen(),
                  ),
                  GoRoute(
                    path: 'schedule',
                    builder: (_, _) => const ScheduleScreen(),
                  ),
                  GoRoute(
                    path: 'campus',
                    builder: (_, _) => const CampusModeScreen(),
                  ),
                  GoRoute(
                    path: 'whatif',
                    builder: (_, _) => const WhatIfPlannerScreen(),
                  ),
                  GoRoute(
                    path: 'focus',
                    builder: (_, _) => const FocusSpaceScreen(),
                  ),
                  GoRoute(
                    path: 'learning',
                    builder: (_, _) => const LearningLibraryScreen(),
                  ),
                  GoRoute(
                    path: 'reviewer',
                    builder: (_, state) {
                      final extra = state.extra as Map<String, dynamic>?;
                      return ReviewerMakerScreen(
                        initialTitle: extra?['title'] as String?,
                        initialSourceText: extra?['sourceText'] as String?,
                        savedReviewer:
                            extra?['savedReviewer'] as Map<String, dynamic>?,
                      );
                    },
                  ),
                  GoRoute(
                    path: 'flashcards',
                    builder: (_, _) => const FlashcardsScreen(),
                  ),
                  GoRoute(
                    path: 'grades',
                    builder: (_, _) => const GradesScreen(),
                  ),
                  GoRoute(
                    path: 'groups',
                    builder: (_, _) => const GroupsScreen(),
                  ),
                  GoRoute(
                    path: 'notes',
                    builder: (_, _) => const QuickNotesScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.snap,
                builder: (_, _) => const TabHubGrid(
                  title: 'Snap & Intelligence',
                  tiles: [
                    HubMenuTile(
                      title: 'Announcement Scanner',
                      subtitle: 'Camera/gallery OCR & field extraction',
                      icon: Icons.document_scanner_rounded,
                      color: AppColors.violet,
                      route: '/snap/announcement',
                    ),
                    HubMenuTile(
                      title: 'Receipt & Payment Scan',
                      subtitle: 'Merchant/date/total OCR drafts',
                      icon: Icons.receipt_long_rounded,
                      color: AppColors.emerald,
                      route: '/snap/receipt',
                    ),
                    HubMenuTile(
                      title: 'SmartVoice & VoiceFinance',
                      subtitle: 'Microphone waveform, STT & text fallback',
                      icon: Icons.mic_rounded,
                      color: AppColors.cyan,
                      route: '/snap/voice',
                    ),
                    HubMenuTile(
                      title: 'AskSnap Assistant',
                      subtitle: 'Local grounded Q&A & TTS response',
                      icon: Icons.psychology_rounded,
                      color: AppColors.amber,
                      route: '/snap/ask',
                    ),
                    HubMenuTile(
                      title: 'SnapMerge & SmartUpdate',
                      subtitle: 'Merge screenshots & detect deadline diffs',
                      icon: Icons.merge_type_rounded,
                      color: AppColors.violet,
                      route: '/snap/merge',
                    ),
                    HubMenuTile(
                      title: 'Documents & PDF Suite',
                      subtitle: 'SnapPDF, Merge, Split, Compress & Scan',
                      icon: Icons.picture_as_pdf_rounded,
                      color: AppColors.coral,
                      route: '/snap/documents',
                    ),
                    HubMenuTile(
                      title: 'SmartPrivacy Redaction',
                      subtitle: 'Irreversible manual pixel redaction',
                      icon: Icons.privacy_tip_rounded,
                      color: AppColors.emerald,
                      route: '/snap/privacy',
                    ),
                  ],
                ),
                routes: [
                  GoRoute(
                    path: 'announcement',
                    builder: (_, _) => const AnnouncementScannerScreen(),
                  ),
                  GoRoute(
                    path: 'merge',
                    builder: (_, _) => const SnapMergeScreen(),
                  ),
                  GoRoute(
                    path: 'update',
                    builder: (_, _) => const SmartUpdateScreen(),
                  ),
                  GoRoute(
                    path: 'voice',
                    builder: (_, _) => const SmartVoiceScreen(),
                  ),
                  GoRoute(
                    path: 'ask',
                    builder: (_, _) => const AskSnapScreen(),
                  ),
                  GoRoute(
                    path: 'receipt',
                    builder: (_, _) => const ReceiptScannerScreen(),
                  ),
                  GoRoute(
                    path: 'documents',
                    builder: (_, _) => const DocumentsSuiteScreen(),
                  ),
                  GoRoute(
                    path: 'privacy',
                    builder: (_, _) => const SmartPrivacyScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.finance,
                builder: (_, _) => const TabHubGrid(
                  title: 'Finance & Savings',
                  tiles: [
                    HubMenuTile(
                      title: 'Expenses & Income',
                      subtitle: 'ExpenseSnap, Income Tracker & Duplicate Guard',
                      icon: Icons.payments_rounded,
                      color: AppColors.emerald,
                      route: '/finance/reports',
                    ),
                    HubMenuTile(
                      title: 'SaveSnap & Envelopes',
                      subtitle: 'Goals, emergency fund & savings simulator',
                      icon: Icons.savings_rounded,
                      color: AppColors.cyan,
                      route: '/finance/savings',
                    ),
                    HubMenuTile(
                      title: 'SmartBudget & Allowance',
                      subtitle: 'Period limits, countdown & budget recovery',
                      icon: Icons.pie_chart_rounded,
                      color: AppColors.violet,
                      route: '/finance/budget',
                    ),
                    HubMenuTile(
                      title: 'Calculator & Split',
                      subtitle: 'Scientific calculator, converter & bill split',
                      icon: Icons.calculate_rounded,
                      color: AppColors.amber,
                      route: '/calculator',
                    ),
                    HubMenuTile(
                      title: 'Financial Analytics',
                      subtitle: 'Category charts, forecast & No-Spend calendar',
                      icon: Icons.analytics_rounded,
                      color: AppColors.cyan,
                      route: '/finance/analytics',
                    ),
                    HubMenuTile(
                      title: 'SchoolPay & Recurring',
                      subtitle: 'School fees & idempotent recurring bills',
                      icon: Icons.school_rounded,
                      color: AppColors.coral,
                      route: '/finance/schoolpay',
                    ),
                  ],
                ),
                routes: [
                  GoRoute(
                    path: 'budget',
                    builder: (_, _) => const BudgetAllowanceScreen(),
                  ),
                  GoRoute(
                    path: 'schoolpay',
                    builder: (_, _) => const SchoolPayAndRecurringScreen(),
                  ),
                  GoRoute(
                    path: 'recurring',
                    builder: (_, _) =>
                        const SchoolPayAndRecurringScreen(recurringMode: true),
                  ),
                  GoRoute(
                    path: 'receipts',
                    builder: (_, _) => const ReceiptVaultScreen(),
                  ),
                  GoRoute(
                    path: 'analytics',
                    builder: (_, _) => const FinanceAnalyticsScreen(),
                  ),
                  GoRoute(
                    path: 'nospend',
                    builder: (_, _) => const NoSpendCalendarScreen(),
                  ),
                  GoRoute(
                    path: 'reports',
                    builder: (_, _) => const FinanceReportsScreen(),
                  ),
                  GoRoute(
                    path: 'savings',
                    builder: (_, _) => const SavingsScreen(),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (_, _) => const TabHubGrid(
                  title: 'Profile & Settings',
                  tiles: [
                    HubMenuTile(
                      title: 'Settings & Hybrid AI',
                      subtitle:
                          'Language (EN/FIL), AI mode & zero-cost controls',
                      icon: Icons.tune_rounded,
                      color: AppColors.violet,
                      route: '/profile/settings',
                    ),
                    HubMenuTile(
                      title: 'Appearance & Dashboard',
                      subtitle:
                          'Themes, card order, haptics & performance mode',
                      icon: Icons.palette_rounded,
                      color: AppColors.cyan,
                      route: '/profile/appearance',
                    ),
                    HubMenuTile(
                      title: 'Security & App Lock',
                      subtitle: 'PIN/biometrics, permissions & data wipe',
                      icon: Icons.shield_rounded,
                      color: AppColors.emerald,
                      route: '/profile/security',
                    ),
                    HubMenuTile(
                      title: 'Backup & Cloud Sync',
                      subtitle: 'Local JSON/AES backup, SmartSync & SyncGuard',
                      icon: Icons.cloud_sync_rounded,
                      color: AppColors.amber,
                      route: '/profile/backup',
                    ),
                    HubMenuTile(
                      title: 'Notifications',
                      subtitle: 'Quiet hours, snooze & reminder logs',
                      icon: Icons.notifications_active_rounded,
                      color: AppColors.coral,
                      route: '/profile/notifications',
                    ),
                    HubMenuTile(
                      title: 'Help, Legal & About',
                      subtitle: 'Offline FAQs, privacy policy & Support info',
                      icon: Icons.help_outline_rounded,
                      color: AppColors.cyan,
                      route: '/profile/help',
                    ),
                    HubMenuTile(
                      title: 'Support DeadlineSnap',
                      subtitle: 'Optional adult-only support & QR status',
                      icon: Icons.volunteer_activism_rounded,
                      color: AppColors.emerald,
                      route: '/profile/support',
                    ),
                  ],
                ),
                routes: [
                  GoRoute(
                    path: 'settings',
                    builder: (_, _) => const SettingsAndAiScreen(),
                  ),
                  GoRoute(
                    path: 'appearance',
                    builder: (_, _) => const AppearanceScreen(),
                  ),
                  GoRoute(
                    path: 'notifications',
                    builder: (_, _) => const NotificationsScreen(),
                  ),
                  GoRoute(
                    path: 'security',
                    builder: (_, _) => const SecurityScreen(),
                  ),
                  GoRoute(
                    path: 'backup',
                    builder: (_, _) => const BackupScreen(),
                  ),
                  GoRoute(path: 'sync', builder: (_, _) => const SyncScreen()),
                  GoRoute(
                    path: 'account',
                    builder: (_, _) => const AccountScreen(),
                  ),
                  GoRoute(
                    path: 'help',
                    builder: (_, _) => const HelpCenterScreen(),
                  ),
                  GoRoute(
                    path: 'legal',
                    builder: (_, _) => const LegalPrivacyScreen(),
                  ),
                  GoRoute(
                    path: 'support',
                    builder: (_, _) => const SupportDeadlineSnapScreen(),
                  ),
                  GoRoute(
                    path: 'about',
                    builder: (_, _) => const AboutAndUpdatesScreen(),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
