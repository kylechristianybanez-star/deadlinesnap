import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';
import '../../data/storage/app_database.dart';

/// #94 SmartSearch — unified local indexed search across tasks, notes,
/// announcements, subjects, schedules, and transactions.
class SmartSearchScreen extends ConsumerStatefulWidget {
  const SmartSearchScreen({super.key});

  @override
  ConsumerState<SmartSearchScreen> createState() => _SmartSearchScreenState();
}

class _SmartSearchScreenState extends ConsumerState<SmartSearchScreen> {
  final _ctrl = TextEditingController();
  List<SearchHit> _hits = [];
  bool _loading = false;
  int _seq = 0;
  String _selectedStore = 'all';

  ({String label, String route, IconData icon, Color accent}) _metaForStore(
    String store,
  ) {
    switch (store) {
      case StorageStores.tasks:
        return (
          label: 'Task',
          route: '/academic/tasks',
          icon: Icons.task_alt_rounded,
          accent: AppColors.violet,
        );
      case StorageStores.notes:
        return (
          label: 'Note',
          route: '/academic/notes',
          icon: Icons.sticky_note_2_rounded,
          accent: AppColors.emerald,
        );
      case StorageStores.announcements:
        return (
          label: 'Notice',
          route: '/academic/vault',
          icon: Icons.campaign_rounded,
          accent: AppColors.amber,
        );
      case StorageStores.subjects:
        return (
          label: 'Subject',
          route: '/academic/subjects',
          icon: Icons.folder_copy_rounded,
          accent: AppColors.cyan,
        );
      case StorageStores.schedules:
        return (
          label: 'Schedule',
          route: '/academic/schedule',
          icon: Icons.calendar_month_rounded,
          accent: AppColors.cyan,
        );
      case StorageStores.transactions:
        return (
          label: 'Ledger',
          route: '/finance/reports',
          icon: Icons.account_balance_wallet_rounded,
          accent: AppColors.emerald,
        );
      case StorageStores.savingsGoals:
        return (
          label: 'Savings',
          route: '/finance/savings',
          icon: Icons.savings_rounded,
          accent: AppColors.amber,
        );
      case StorageStores.reviewers:
        return (
          label: 'Reviewer',
          route: '/academic/learning',
          icon: Icons.auto_stories_rounded,
          accent: AppColors.cyan,
        );
      case StorageStores.flashcards:
        return (
          label: 'Flashcard',
          route: '/academic/flashcards',
          icon: Icons.style_rounded,
          accent: AppColors.violet,
        );
      case StorageStores.groups:
        return (
          label: 'Group',
          route: '/academic/groups',
          icon: Icons.groups_rounded,
          accent: AppColors.cyan,
        );
      case StorageStores.semesters:
        return (
          label: 'Semester',
          route: '/academic/semesters',
          icon: Icons.date_range_rounded,
          accent: AppColors.violetSoft,
        );
      case StorageStores.grades:
        return (
          label: 'Grade',
          route: '/academic/grades',
          icon: Icons.grade_rounded,
          accent: AppColors.emerald,
        );
      case StorageStores.taskHistory:
        return (
          label: 'History',
          route: '/academic/history',
          icon: Icons.history_rounded,
          accent: AppColors.amber,
        );
      case StorageStores.recurringExpenses:
        return (
          label: 'Recurring Bill',
          route: '/finance/recurring',
          icon: Icons.repeat_rounded,
          accent: AppColors.coral,
        );
      case StorageStores.calcHistory:
        return (
          label: 'Calculation',
          route: '/calculator',
          icon: Icons.calculate_rounded,
          accent: AppColors.cyan,
        );
      default:
        return (
          label: store.replaceAll('_', ' '),
          route: '/',
          icon: Icons.manage_search_rounded,
          accent: AppColors.slateMuted,
        );
    }
  }

  Future<void> _runSearch(String query) async {
    final mySeq = ++_seq;
    if (query.trim().isEmpty) {
      setState(() {
        _hits = [];
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    final res = await ref.read(appDatabaseProvider).searchAll(query);
    if (mounted && mySeq == _seq) {
      setState(() {
        _hits = res;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stores = <String>['all', ...{for (final h in _hits) h.store}];
    final activeStore = stores.contains(_selectedStore) ? _selectedStore : 'all';
    final filtered = activeStore == 'all'
        ? _hits
        : _hits.where((h) => h.store == activeStore).toList();
    final hasQuery = _ctrl.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('SmartSearch (Local Index)')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _ctrl,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'Search tasks, notes, announcements, expenses...',
                suffixIcon: hasQuery
                    ? IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _ctrl.clear();
                          _runSearch('');
                        },
                      )
                    : null,
              ),
              onChanged: _runSearch,
            ),
          ),
          if (_hits.isNotEmpty)
            SizedBox(
              height: 42,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: stores.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, i) {
                  final s = stores[i];
                  final label = s == 'all'
                      ? 'All (${_hits.length})'
                      : _metaForStore(s).label;
                  return ChoiceChip(
                    label: Text(label),
                    selected: activeStore == s,
                    onSelected: (_) => setState(() => _selectedStore = s),
                  );
                },
              ),
            ),
          if (_loading) const LinearProgressIndicator(),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      hasQuery && !_loading
                          ? 'No local records match "${_ctrl.text.trim()}".'
                          : 'Enter keywords to search all local records.',
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final h = filtered[i];
                      final meta = _metaForStore(h.store);
                      return GlassCard(
                        onTap: () => context.push(meta.route),
                        borderColor: meta.accent.withValues(alpha: 0.3),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: meta.accent.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(meta.icon, color: meta.accent),
                          ),
                          title: Text(h.title),
                          subtitle: Text(
                            '${meta.label} · ${h.snippet}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: meta.accent,
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
