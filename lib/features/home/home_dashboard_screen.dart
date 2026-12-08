import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/catalog/feature_catalog.dart';
import '../../core/config/app_config.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';
import '../../domain/finance/ledger_analytics_engine.dart';
import '../../domain/models/app_models.dart';
import '../../services/sync/sync_and_backup_service.dart';
import '../startup/startup_flow.dart';

/// Home tab displaying academic/financial summaries, upcoming deadlines,
/// four quick actions (Scan, Voice, Calculator, Tools), and customizable cards.
class HomeDashboardScreen extends ConsumerStatefulWidget {
  const HomeDashboardScreen({super.key});

  static void resetNoticeFlag() =>
      _HomeDashboardScreenState._noticeShownThisSession = false;

  @override
  ConsumerState<HomeDashboardScreen> createState() =>
      _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends ConsumerState<HomeDashboardScreen> {
  static bool _noticeShownThisSession = false;
  DateTime _trackedToday = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );
  DateTime _selectedStripDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );

  static bool _sameDay(DateTime a, DateTime b) {
    final al = a.toLocal();
    final bl = b.toLocal();
    return al.year == bl.year && al.month == bl.month && al.day == bl.day;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _noticeShownThisSession) return;
      final prefs = ref.read(preferencesProvider);
      if (!prefs.dontShowStartupSupportNotice) {
        _noticeShownThisSession = true;
        showDialog<void>(
          context: context,
          builder: (_) => const StartupSupportNoticeDialog(),
        );
      }
    });
  }

  void _openToolsHub(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _ToolsHubSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesProvider);
    final lang = prefs.languageCode == 'fil' ? AppLanguage.fil : AppLanguage.en;
    final strings = AppStrings(lang);
    final tasks = ref.watch(tasksProvider);
    final transactions = ref.watch(transactionsProvider);
    final goals = ref.watch(savingsGoalsProvider);

    final activeTasks =
        tasks
            .where(
              (t) =>
                  t.status == TaskStatus.todo ||
                  t.status == TaskStatus.inProgress,
            )
            .toList()
          ..sort((a, b) {
            if (a.dueDate == null && b.dueDate == null) return 0;
            if (a.dueDate == null) return 1;
            if (b.dueDate == null) return -1;
            return a.dueDate!.compareTo(b.dueDate!);
          });

    final now = DateTime.now();
    final schedules = ref.watch(schedulesProvider);
    final overdueCount = activeTasks
        .where((t) => t.dueDate != null && t.dueDate!.isBefore(now))
        .length;

    final ledgerSummary = LedgerAnalyticsEngine.summarize(transactions);
    final totalExpenseCentavos = ledgerSummary.expenseCentavos;
    final totalIncomeCentavos = ledgerSummary.incomeCentavos;
    final netCashCentavos = ledgerSummary.netCashCentavos;

    int totalSavedCentavos = 0;
    for (final g in goals) {
      totalSavedCentavos += g.savedCentavos;
    }

    final cards = <String, Widget>{
      'academic_summary': GlassCard(
        onTap: () => context.go('/academic'),
        semanticLabel: strings.t('academic_summary'),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.violet.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.school_rounded, color: AppColors.violet),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.t('academic_summary'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${activeTasks.length} active · $overdueCount overdue',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
      'finance_summary': GlassCard(
        onTap: () => context.go('/finance'),
        semanticLabel: strings.t('finance_summary'),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.emerald.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.account_balance_wallet_rounded,
                color: AppColors.emerald,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    strings.t('finance_summary'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'In: ${AppStrings.formatPhpFromCentavos(totalIncomeCentavos)} · Out: ${AppStrings.formatPhpFromCentavos(totalExpenseCentavos)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
      'savings_progress': GlassCard(
        onTap: () => context.push('/finance/savings'),
        semanticLabel: 'Savings Progress',
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.cyan.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.savings_rounded, color: AppColors.cyan),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total Saved (${goals.length} goals)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    AppStrings.formatPhpFromCentavos(totalSavedCentavos),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
      'upcoming_deadlines': GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  strings.t('upcoming_deadlines'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                TextButton(
                  onPressed: () => context.push('/academic/tasks'),
                  child: const Text('View All'),
                ),
              ],
            ),
            if (activeTasks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.t('no_tasks_yet'),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: () => context.push('/academic/tasks'),
                          icon: const Icon(Icons.add_task_rounded, size: 16),
                          label: const Text('Add Task'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => context.push('/snap/announcement'),
                          icon: const Icon(
                            Icons.document_scanner_rounded,
                            size: 16,
                          ),
                          label: const Text('Scan Notice'),
                        ),
                      ],
                    ),
                  ],
                ),
              )
            else
              ...activeTasks
                  .take(4)
                  .map(
                    (task) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.assignment_outlined,
                        color:
                            task.dueDate != null && task.dueDate!.isBefore(now)
                            ? AppColors.coral
                            : AppColors.cyan,
                      ),
                      title: Text(task.title),
                      subtitle: Text(
                        task.dueDate != null
                            ? AppStrings.formatDateTime(
                                task.dueDate!,
                                lang: lang,
                              )
                            : 'No due date',
                      ),
                      onTap: () => context.push('/academic/tasks'),
                    ),
                  ),
          ],
        ),
      ),
      'class_pulse': GlassCard(
        onTap: () => context.push('/academic/schedule'),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.amber.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.schedule_rounded, color: AppColors.amber),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ClassPulse & Schedule',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${ref.watch(schedulesProvider).length} scheduled entries',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded),
          ],
        ),
      ),
    };

    final visibleCards = prefs.dashboardCardOrder
        .where((id) => !prefs.hiddenDashboardCards.contains(id))
        .where(cards.containsKey)
        .toList();

    final animate = !prefs.performanceMode;

    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConfig.appName),
        actions: [
          IconButton(
            tooltip: 'SmartSearch',
            onPressed: () => context.push('/search'),
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: 'Tools Hub (152 Features)',
            onPressed: () => _openToolsHub(context),
            icon: const Icon(Icons.apps_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          AnimatedReveal(
            index: 0,
            enabled: animate,
            child: FuturisticHeroBanner(
              colors: const [
                Color(0xFF4C1D95),
                Color(0xFF2563EB),
                Color(0xFF0E7490),
              ],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Chip(
                        label: Text(
                          AppConfig.zeroCostMode
                              ? strings.t('zero_cost_badge')
                              : 'Custom Gateway',
                        ),
                        backgroundColor: Colors.black26,
                        labelStyle: const TextStyle(color: Colors.white),
                      ),
                      Chip(
                        label: Text(
                          ref.watch(syncServiceProvider).currentAccountEmail ??
                              strings.t('guest_mode'),
                        ),
                        backgroundColor: Colors.black26,
                        labelStyle: const TextStyle(color: Colors.white),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    strings.t('tagline'),
                    style: Theme.of(
                      context,
                    ).textTheme.titleLarge?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _HeroMetricPill(
                        label: 'Tasks',
                        value: '${activeTasks.length} due',
                        color: AppColors.cyan,
                        onTap: () => context.push('/academic/tasks'),
                      ),
                      _HeroMetricPill(
                        label: 'Cash',
                        value: AppStrings.formatPhpFromCentavos(
                          netCashCentavos,
                        ),
                        color: AppColors.emerald,
                        onTap: () => context.push('/finance/reports'),
                      ),
                      _HeroMetricPill(
                        label: 'Saved',
                        value: AppStrings.formatPhpFromCentavos(
                          totalSavedCentavos,
                        ),
                        color: AppColors.amber,
                        onTap: () => context.push('/finance/savings'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Four quick actions: Scan, Voice, Calculator, Tools
          AnimatedReveal(
            index: 1,
            enabled: animate,
            child: Row(
              children: [
                _QuickActionTile(
                  icon: Icons.document_scanner_rounded,
                  label: strings.t('quick_scan'),
                  color: AppColors.violet,
                  onTap: () => context.push('/snap/announcement'),
                ),
                const SizedBox(width: 10),
                _QuickActionTile(
                  icon: Icons.mic_rounded,
                  label: strings.t('quick_voice'),
                  color: AppColors.cyan,
                  onTap: () => context.push('/snap/voice'),
                ),
                const SizedBox(width: 10),
                _QuickActionTile(
                  icon: Icons.calculate_rounded,
                  label: strings.t('quick_calc'),
                  color: AppColors.emerald,
                  onTap: () => context.push('/calculator'),
                ),
                const SizedBox(width: 10),
                _QuickActionTile(
                  icon: Icons.grid_view_rounded,
                  label: strings.t('quick_tools'),
                  color: AppColors.amber,
                  onTap: () => _openToolsHub(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          AnimatedReveal(
            index: 2,
            enabled: animate,
            child: _buildWeekCalendarStrip(
              context,
              now,
              activeTasks,
              schedules,
              animate,
            ),
          ),
          const SizedBox(height: 16),
          for (int i = 0; i < visibleCards.length; i++) ...[
            AnimatedReveal(
              index: (i + 2).clamp(0, 6),
              enabled: animate,
              child: cards[visibleCards[i]]!,
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _buildWeekCalendarStrip(
    BuildContext context,
    DateTime now,
    List<TaskModel> activeTasks,
    List<ScheduleEntryModel> schedules,
    bool animate,
  ) {
    final today = DateTime(now.year, now.month, now.day);
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    if (!_sameDay(_trackedToday, today)) {
      final prevToday = _trackedToday;
      _trackedToday = today;
      if (_sameDay(_selectedStripDate, prevToday) ||
          _selectedStripDate.isBefore(weekStart) ||
          _selectedStripDate.isAfter(weekStart.add(const Duration(days: 6)))) {
        _selectedStripDate = today;
      }
    }
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    final dayTasks = activeTasks
        .where(
          (t) => t.dueDate != null && _sameDay(t.dueDate!, _selectedStripDate),
        )
        .toList();
    final dayEvents = schedules
        .where(
          (e) =>
              (e.specificDate != null &&
                  _sameDay(e.specificDate!, _selectedStripDate)) ||
              (e.specificDate == null &&
                  e.dayOfWeek == _selectedStripDate.weekday),
        )
        .toList()
      ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

    return GlassCard(
      borderColor: AppColors.cyan.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.calendar_month_rounded,
                size: 18,
                color: AppColors.cyan,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'This Week Radar',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton.icon(
                onPressed: () => context.push('/academic/schedule'),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: const Text('Full Calendar'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (int i = 0; i < 7; i++)
                Expanded(
                  child: Builder(
                    builder: (context) {
                      final d = weekStart.add(Duration(days: i));
                      final isSelected = _sameDay(d, _selectedStripDate);
                      final isToday = _sameDay(d, today);
                      bool matchesStripDay(ScheduleEntryModel e) =>
                          (e.specificDate != null &&
                              _sameDay(e.specificDate!, d)) ||
                          (e.specificDate == null && e.dayOfWeek == d.weekday);
                      final hasExam = schedules.any(
                        (e) => e.kind == 'exam' && matchesStripDay(e),
                      );
                      final hasQuiz = schedules.any(
                        (e) => e.kind == 'quiz' && matchesStripDay(e),
                      );
                      final hasDeadline = activeTasks.any(
                        (t) => t.dueDate != null && _sameDay(t.dueDate!, d),
                      );
                      final hasEvent = schedules.any(
                        (e) =>
                            (e.kind == 'event' || e.kind == 'group_meeting') &&
                            matchesStripDay(e),
                      );
                      final hasClass = schedules.any(
                        (e) =>
                            (e.kind == 'class' || e.kind == 'study') &&
                            matchesStripDay(e),
                      );
                      final dots = [
                        if (hasExam) AppColors.coral,
                        if (hasQuiz) AppColors.amber,
                        if (hasDeadline) AppColors.cyan,
                        if (hasEvent) AppColors.violetSoft,
                        if (hasClass) AppColors.emerald,
                      ];

                      return GestureDetector(
                        onTap: () => setState(() => _selectedStripDate = d),
                        child: AnimatedContainer(
                          duration: Duration(milliseconds: animate ? 180 : 0),
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            gradient: isSelected
                                ? const LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [AppColors.cyan, AppColors.violet],
                                  )
                                : null,
                            color: isSelected
                                ? null
                                : AppColors.midnightElevated.withValues(
                                    alpha: 0.35,
                                  ),
                            border: Border.all(
                              color: isSelected
                                  ? Colors.white70
                                  : (isToday
                                        ? AppColors.cyan
                                        : Colors.white12),
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                labels[i],
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: isSelected
                                      ? Colors.white
                                      : AppColors.slateMuted,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${d.day}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: isSelected
                                      ? Colors.white
                                      : (isToday ? AppColors.cyan : null),
                                ),
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                height: 5,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    for (final dot in dots.take(3))
                                      Container(
                                        width: 4.5,
                                        height: 4.5,
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? Colors.white
                                              : dot,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          AnimatedSwitcher(
            duration: Duration(milliseconds: animate ? 200 : 0),
            child: Column(
              key: ValueKey(
                'strip-${_selectedStripDate.year}-${_selectedStripDate.month}-${_selectedStripDate.day}-${dayTasks.length}-${dayEvents.length}',
              ),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (dayTasks.isEmpty && dayEvents.isEmpty)
                  Text(
                    'No deadlines, quizzes, or exams on ${AppStrings.formatDate(_selectedStripDate)}.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else ...[
                  for (final e in dayEvents.take(3))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        switch (e.kind) {
                          'exam' => Icons.fact_check_rounded,
                          'quiz' => Icons.quiz_rounded,
                          'group_meeting' => Icons.groups_rounded,
                          'class' => Icons.class_rounded,
                          'study' => Icons.menu_book_rounded,
                          _ => Icons.celebration_rounded,
                        },
                        size: 18,
                        color: switch (e.kind) {
                          'exam' => AppColors.coral,
                          'quiz' => AppColors.amber,
                          'class' => AppColors.emerald,
                          'study' => AppColors.cyan,
                          _ => AppColors.violetSoft,
                        },
                      ),
                      title: Text(
                        '${e.kind.replaceAll('_', ' ').toUpperCase()}: ${e.title}',
                      ),
                      onTap: () => context.push('/academic/schedule'),
                    ),
                  for (final t in dayTasks.take(2))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.assignment_outlined,
                        size: 18,
                        color: AppColors.cyan,
                      ),
                      title: Text('DEADLINE: ${t.title}'),
                      onTap: () => context.push('/academic/tasks'),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HeroMetricPill extends StatelessWidget {
  const _HeroMetricPill({
    required this.label,
    required this.value,
    required this.color,
    this.onTap,
  });

  final String label;
  final String value;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black26,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: RichText(
          text: TextSpan(
            children: [
              TextSpan(
                text: '$label: ',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
              TextSpan(
                text: value,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GlassCard(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        borderColor: color.withValues(alpha: 0.35),
        glowColor: color,
        onTap: onTap,
        semanticLabel: label,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _ToolsHubSheet extends StatefulWidget {
  const _ToolsHubSheet();

  @override
  State<_ToolsHubSheet> createState() => _ToolsHubSheetState();
}

class _ToolsHubSheetState extends State<_ToolsHubSheet> {
  String _query = '';
  String _selectedCategory = 'All';

  @override
  Widget build(BuildContext context) {
    final categories = [
      'All',
      ...FeatureCatalog.all.map((f) => f.category).toSet(),
    ];

    final filtered = FeatureCatalog.all.where((f) {
      final matchesCat =
          _selectedCategory == 'All' || f.category == _selectedCategory;
      final q = _query.trim().toLowerCase();
      final matchesQuery =
          q.isEmpty ||
          f.name.toLowerCase().contains(q) ||
          f.summary.toLowerCase().contains(q) ||
          f.id.toString() == q;
      return matchesCat && matchesQuery;
    }).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Tools Hub (${filtered.length}/152)',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'Search all 152 modules by name, ID, or purpose...',
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final cat = categories[i];
                  return ChoiceChip(
                    label: Text(cat),
                    selected: _selectedCategory == cat,
                    onSelected: (_) => setState(() => _selectedCategory = cat),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.builder(
                controller: scrollController,
                itemCount: filtered.length,
                itemBuilder: (context, i) {
                  final f = filtered[i];
                  return ListTile(
                    leading: CircleAvatar(
                      radius: 16,
                      child: Text(
                        '${f.id}',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                    title: Text(f.name),
                    subtitle: Text('${f.category} · ${f.summary}'),
                    trailing: const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 14,
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push(f.route);
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}
