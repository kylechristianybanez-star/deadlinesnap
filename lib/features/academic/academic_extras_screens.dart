import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';
import '../../data/storage/app_database.dart';
import '../../domain/academic/academic_engines.dart';
import '../../domain/models/app_models.dart';

const _uuid = Uuid();

/// #16 Deadline Radar — 7-day workload forecast chart & daily breakdown.
class DeadlineRadarScreen extends ConsumerWidget {
  const DeadlineRadarScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final counts = List<int>.filled(7, 0);
    for (final t in tasks) {
      if (t.status == TaskStatus.completed ||
          t.status == TaskStatus.archived ||
          t.status == TaskStatus.trashed) {
        continue;
      }
      if (t.dueDate == null) continue;
      final localDue = t.dueDate!.toLocal();
      final d = DateTime(localDue.year, localDue.month, localDue.day);
      final diff = d.difference(today).inDays;
      if (diff >= 0 && diff < 7) counts[diff]++;
    }

    final total7d = counts.fold<int>(0, (s, c) => s + c);
    final peakCount = counts.reduce((a, b) => a > b ? a : b);

    return Scaffold(
      appBar: AppBar(title: const Text('Deadline Radar (7 Days)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '7-DAY WORKLOAD FORECAST',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.cyan,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$total7d Deadline(s) Next 7 Days',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Due (7d)',
                        value: '$total7d',
                        icon: Icons.radar_rounded,
                        accent: AppColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Peak Day',
                        value: '$peakCount',
                        icon: Icons.local_fire_department_rounded,
                        accent: peakCount >= 3
                            ? AppColors.coral
                            : AppColors.emerald,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Upcoming Workload Distribution',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                SizedBox(
                  height: 200,
                  child: BarChart(
                    BarChartData(
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        leftTitles: const AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 28,
                          ),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            getTitlesWidget: (val, _) {
                              final idx = val.toInt();
                              final day = today.add(Duration(days: idx));
                              return Text(
                                '${day.month}/${day.day}',
                                style: const TextStyle(fontSize: 11),
                              );
                            },
                          ),
                        ),
                      ),
                      barGroups: [
                        for (int i = 0; i < 7; i++)
                          BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: counts[i].toDouble(),
                                width: 18,
                                borderRadius: BorderRadius.circular(6),
                                color: counts[i] >= 3
                                    ? AppColors.coral
                                    : AppColors.cyan,
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < 7; i++)
            Builder(
              builder: (context) {
                final dayDate = today.add(Duration(days: i));
                final dayTasks = tasks.where((t) {
                  if (t.status == TaskStatus.completed ||
                      t.status == TaskStatus.trashed ||
                      t.dueDate == null) {
                    return false;
                  }
                  final d = t.dueDate!;
                  return d.year == dayDate.year &&
                      d.month == dayDate.month &&
                      d.day == dayDate.day;
                }).toList();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GlassCard(
                    onTap: () => context.push('/academic/tasks'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              AppStrings.formatDate(dayDate),
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Chip(
                              label: Text('${counts[i]} due'),
                              backgroundColor: counts[i] >= 3
                                  ? AppColors.coral.withValues(alpha: 0.2)
                                  : AppColors.violet.withValues(alpha: 0.16),
                            ),
                          ],
                        ),
                        if (dayTasks.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          for (final t in dayTasks.take(3))
                            Text(
                              '• ${t.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

/// #19 Announcement Vault — searchable stored announcements.
class AnnouncementVaultScreen extends ConsumerStatefulWidget {
  const AnnouncementVaultScreen({super.key});

  @override
  ConsumerState<AnnouncementVaultScreen> createState() =>
      _AnnouncementVaultScreenState();
}

class _AnnouncementVaultScreenState
    extends ConsumerState<AnnouncementVaultScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(announcementsProvider).where((a) {
      final q = _query.trim().toLowerCase();
      return q.isEmpty ||
          a.title.toLowerCase().contains(q) ||
          a.rawText.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Announcement Vault')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: FuturisticHeroBanner(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(
                    Icons.campaign_rounded,
                    color: AppColors.cyan,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'ANNOUNCEMENT VAULT',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: AppColors.cyan,
                                letterSpacing: 1.1,
                              ),
                        ),
                        Text(
                          '${items.length} Saved Notice(s)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Search saved announcements...',
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.campaign_outlined,
                            size: 48,
                            color: AppColors.cyan,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'No saved announcements yet. Scan one from Snap.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          FilledButton.icon(
                            onPressed: () => context.push('/snap/announcement'),
                            icon: const Icon(Icons.document_scanner_rounded),
                            label: const Text('Scan Announcement'),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final a = items[i];
                      final formattedDates = a.detectedDates.map((iso) {
                        final parsed = DateTime.tryParse(iso);
                        return parsed != null
                            ? AppStrings.formatDate(parsed)
                            : iso;
                      }).toList();
                      return GlassCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    a.title,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Create task from notice',
                                  icon: const Icon(
                                    Icons.add_task_rounded,
                                    size: 18,
                                    color: AppColors.emerald,
                                  ),
                                  onPressed: () async {
                                    final exists = ref.read(tasksProvider).any(
                                          (t) =>
                                              t.sourceAnnouncementId == a.id &&
                                              t.status != TaskStatus.trashed,
                                        );
                                    if (exists) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          const SnackBar(
                                            content: Text(
                                              'Task for this notice already exists.',
                                            ),
                                          ),
                                        );
                                      }
                                      return;
                                    }
                                    final now = DateTime.now().toUtc();
                                    final due = a.detectedDates.isNotEmpty
                                        ? DateTime.tryParse(
                                            a.detectedDates.first,
                                          )
                                        : null;
                                    final draft = TaskModel(
                                      id: _uuid.v4(),
                                      title: a.title,
                                      notes: a.rawText,
                                      dueDate: due,
                                      subtasks: [
                                        for (final r in a.detectedRequirements)
                                          SubtaskItem(id: _uuid.v4(), title: r),
                                      ],
                                      sourceAnnouncementId: a.id,
                                      createdAt: now,
                                      updatedAt: now,
                                    );
                                    final t = draft.copyWith(
                                      priority: SmartPriorityEngine.evaluate(
                                        draft,
                                      ).effectivePriority,
                                    );
                                    await ref
                                        .read(tasksProvider.notifier)
                                        .upsert(t);
                                    await recordTaskHistory(ref, t, 'created');
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Created task "${a.title}"',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                ),
                                IconButton(
                                  tooltip: 'Copy announcement',
                                  icon: const Icon(Icons.copy_rounded, size: 18),
                                  onPressed: () {
                                    Clipboard.setData(
                                      ClipboardData(text: a.rawText),
                                    );
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Copied notice text.'),
                                      ),
                                    );
                                  },
                                ),
                                IconButton(
                                  tooltip: 'Send to Reviewer Maker',
                                  icon: const Icon(
                                    Icons.auto_fix_high_rounded,
                                    size: 18,
                                    color: AppColors.cyan,
                                  ),
                                  onPressed: () => context.push(
                                    '/academic/reviewer',
                                    extra: {
                                      'title': a.title,
                                      'sourceText': a.rawText,
                                    },
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Delete announcement',
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                  ),
                                  onPressed: () async {
                                    final ok = await showConfirmDeleteDialog(
                                      context,
                                      title: 'Delete Announcement?',
                                      message: 'Remove "${a.title}" from Vault?',
                                    );
                                    if (ok) {
                                      await ref
                                          .read(announcementsProvider.notifier)
                                          .remove(a.id);
                                    }
                                  },
                                ),
                              ],
                            ),
                            Text(a.rawText),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                Chip(label: Text(a.sourceLabel)),
                                if (formattedDates.isNotEmpty)
                                  Chip(
                                    label: Text(
                                      'Dates: ${formattedDates.join(', ')}',
                                    ),
                                  ),
                              ],
                            ),
                          ],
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

/// #20 Academic Time Machine — task mutation audit log & one-tap restore.
class TimeMachineScreen extends ConsumerWidget {
  const TimeMachineScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = [...ref.watch(taskHistoryProvider)]
      ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Academic Time Machine'),
        actions: [
          if (entries.isNotEmpty)
            IconButton(
              tooltip: 'Clear History',
              icon: const Icon(Icons.delete_sweep_rounded),
              onPressed: () async {
                final ok = await showConfirmDeleteDialog(
                  context,
                  title: 'Clear Time Machine Log?',
                  message:
                      'Remove all ${entries.length} task history snapshots? Current tasks are not deleted.',
                  confirmLabel: 'Clear Log',
                );
                if (ok) {
                  await ref
                      .read(appDatabaseProvider)
                      .clearStore(StorageStores.taskHistory);
                  await ref.read(taskHistoryProvider.notifier).load();
                }
              },
            ),
        ],
      ),
      body: entries.isEmpty
          ? const Center(
              child: Text('Task changes appear here for safe one-tap restore.'),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: entries.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final entry = entries[i];
                final snapshot = TaskModel.fromJson(entry.snapshotJson);
                return GlassCard(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${snapshot.title} (${entry.action})'),
                    subtitle: Text(
                      '${AppStrings.formatDateTime(entry.recordedAt)} · Status: ${snapshot.status.name}',
                    ),
                    trailing: FilledButton.tonalIcon(
                      icon: const Icon(Icons.restore_rounded, size: 18),
                      onPressed: () async {
                        final existingTask = ref
                            .read(tasksProvider)
                            .where((t) => t.id == snapshot.id)
                            .firstOrNull;
                        final nextVer =
                            (existingTask?.version ?? snapshot.version) + 1;
                        final draft = snapshot.copyWith(
                          updatedAt: DateTime.now().toUtc(),
                          version: nextVer,
                        );
                        final restored = draft.copyWith(
                          priority: SmartPriorityEngine.evaluate(
                            draft,
                          ).effectivePriority,
                        );
                        await ref.read(tasksProvider.notifier).upsert(restored);
                        await recordTaskHistory(
                          ref,
                          restored,
                          'time_machine_restore',
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Restored "${snapshot.title}"'),
                            ),
                          );
                        }
                      },
                      label: const Text('Restore'),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

/// #21 Subject Manager & #28 SmartPack materials checklist.
class SubjectsScreen extends ConsumerStatefulWidget {
  const SubjectsScreen({super.key});

  @override
  ConsumerState<SubjectsScreen> createState() => _SubjectsScreenState();
}

class _SubjectsScreenState extends ConsumerState<SubjectsScreen> {
  Future<void> _openEditor([SubjectModel? existing]) async {
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final profCtrl = TextEditingController(text: existing?.instructor ?? '');
    final matCtrl = TextEditingController(
      text: existing?.materials.join(', ') ?? '',
    );
    int colorHex = existing?.colorHex ?? AppColors.violet.toARGB32();
    final semesters = ref.read(semestersProvider);
    String? semesterId = existing?.semesterId;
    if (semesters.isNotEmpty &&
        semesterId != null &&
        !semesters.any((sem) => sem.id == semesterId)) {
      semesterId = null;
    }

    final palette = [
      AppColors.violet,
      AppColors.cyan,
      AppColors.emerald,
      AppColors.amber,
      AppColors.coral,
    ];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          title: FuturisticDialogHeader(
            icon: existing == null ? Icons.folder_copy_rounded : Icons.edit_rounded,
            title: existing == null ? 'Add Subject' : 'Edit Subject',
            subtitle: 'Course details & SmartPack checklist',
            accent: Color(colorHex),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Code *',
                    hintText: 'e.g., CS 101',
                    prefixIcon: Icon(Icons.tag_rounded),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Title *',
                    hintText: 'e.g., Data Structures',
                    prefixIcon: Icon(Icons.book_outlined),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: profCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Instructor',
                    prefixIcon: Icon(Icons.person_outline_rounded),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: matCtrl,
                  decoration: const InputDecoration(
                    labelText: 'SmartPack Materials (comma-separated)',
                    hintText: 'e.g., SciCal, Lab Coat, Notebook',
                    prefixIcon: Icon(Icons.backpack_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                Text('Tag Color', style: Theme.of(ctx).textTheme.labelMedium),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final c in palette)
                      GestureDetector(
                        onTap: () => setDlg(() => colorHex = c.toARGB32()),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: c,
                            shape: BoxShape.circle,
                            border: colorHex == c.toARGB32()
                                ? Border.all(color: Colors.white, width: 2.5)
                                : null,
                          ),
                        ),
                      ),
                  ],
                ),
                if (semesters.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    initialValue: semesterId,
                    decoration: const InputDecoration(
                      labelText: 'Semester / Term',
                      prefixIcon: Icon(Icons.date_range_rounded),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Unassigned'),
                      ),
                      ...semesters.map(
                        (sem) => DropdownMenuItem<String?>(
                          value: sem.id,
                          child: Text(sem.name),
                        ),
                      ),
                    ],
                    onChanged: (v) => setDlg(() => semesterId = v),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.check_rounded),
              onPressed: () {
                if (codeCtrl.text.trim().isEmpty ||
                    titleCtrl.text.trim().isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('Enter both a subject code and title.'),
                    ),
                  );
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              label: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && mounted) {
      final materials = matCtrl.text
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      await ref
          .read(subjectsProvider.notifier)
          .upsert(
            SubjectModel(
              id: existing?.id ?? _uuid.v4(),
              code: codeCtrl.text.trim(),
              title: titleCtrl.text.trim(),
              instructor: profCtrl.text.trim().isEmpty
                  ? null
                  : profCtrl.text.trim(),
              colorHex: colorHex,
              semesterId: semesterId,
              materials: materials,
              updatedAt: DateTime.now().toUtc(),
              version: (existing?.version ?? 0) + 1,
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final subjects = ref.watch(subjectsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Subjects & SmartPack')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Subject'),
      ),
      body: subjects.isEmpty
          ? const Center(
              child: Text('No subjects yet. Add one with SmartPack items.'),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: subjects.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final s = subjects[i];
                return GlassCard(
                  onTap: () => _openEditor(s),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 10,
                            backgroundColor: Color(s.colorHex),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${s.code} · ${s.title}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Delete subject',
                            icon: const Icon(Icons.delete_outline_rounded),
                            onPressed: () async {
                              final ok = await showConfirmDeleteDialog(
                                context,
                                title: 'Delete Subject?',
                                message: 'Remove "${s.code} · ${s.title}"?',
                              );
                              if (ok) {
                                final now = DateTime.now().toUtc();
                                for (final t in ref.read(tasksProvider)) {
                                  if (t.subjectId == s.id) {
                                    await ref
                                        .read(tasksProvider.notifier)
                                        .upsert(
                                          t.copyWith(
                                            clearSubjectId: true,
                                            updatedAt: now,
                                            version: t.version + 1,
                                          ),
                                        );
                                  }
                                }
                                for (final sc in ref.read(schedulesProvider)) {
                                  if (sc.subjectId == s.id) {
                                    await ref
                                        .read(schedulesProvider.notifier)
                                        .upsert(
                                          ScheduleEntryModel(
                                            id: sc.id,
                                            title: sc.title,
                                            subjectId: null,
                                            dayOfWeek: sc.dayOfWeek,
                                            startMinutes: sc.startMinutes,
                                            endMinutes: sc.endMinutes,
                                            room: sc.room,
                                            kind: sc.kind,
                                            specificDate: sc.specificDate,
                                            updatedAt: now,
                                          ),
                                        );
                                  }
                                }
                                for (final n in ref.read(quickNotesProvider)) {
                                  if (n.subjectId == s.id) {
                                    await ref
                                        .read(quickNotesProvider.notifier)
                                        .upsert(
                                          QuickNoteModel(
                                            id: n.id,
                                            title: n.title,
                                            content: n.content,
                                            subjectId: null,
                                            tags: n.tags,
                                            updatedAt: now,
                                          ),
                                        );
                                  }
                                }
                                for (final g in ref.read(gradesProvider)) {
                                  if (g.subjectId == s.id) {
                                    await ref
                                        .read(gradesProvider.notifier)
                                        .upsert(
                                          GradeComponentModel(
                                            id: g.id,
                                            subjectId: 'default',
                                            name: g.name,
                                            weightPercent: g.weightPercent,
                                            scorePercent: g.scorePercent,
                                          ),
                                        );
                                  }
                                }
                                await ref
                                    .read(subjectsProvider.notifier)
                                    .remove(s.id);
                              }
                            },
                          ),
                        ],
                      ),
                      if (s.instructor != null) Text('Prof: ${s.instructor}'),
                      if (s.materials.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Wrap(
                            spacing: 6,
                            children: s.materials
                                .map((m) => Chip(label: Text(m)))
                                .toList(),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

/// #22 Semester Manager — terms, dates & archive.
class SemestersScreen extends ConsumerWidget {
  const SemestersScreen({super.key});

  Future<void> _openSemesterEditor(
    BuildContext context,
    WidgetRef ref, [
    SemesterModel? existing,
  ]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    var startDate = existing?.startDate ?? DateTime.now();
    var endDate =
        existing?.endDate ?? DateTime.now().add(const Duration(days: 120));

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          title: FuturisticDialogHeader(
            icon: existing == null ? Icons.date_range_rounded : Icons.edit_rounded,
            title: existing == null ? 'New Semester' : 'Edit Semester',
            subtitle: 'Configure term dates & status',
            accent: AppColors.cyan,
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Term Name *',
                  hintText: 'e.g., 1st Sem AY 2026-2027',
                  prefixIcon: Icon(Icons.school_outlined),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: startDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) setDlg(() => startDate = picked);
                      },
                      icon: const Icon(Icons.event_rounded, size: 16),
                      label: Text('Start: ${AppStrings.formatDate(startDate)}'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: endDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) setDlg(() => endDate = picked);
                      },
                      icon: const Icon(Icons.event_available_rounded, size: 16),
                      label: Text('End: ${AppStrings.formatDate(endDate)}'),
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton.icon(
              icon: const Icon(Icons.check_rounded),
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Please enter a term name.')),
                  );
                  return;
                }
                if (endDate.isBefore(startDate)) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text('End date must be after start date.'),
                    ),
                  );
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              label: Text(existing == null ? 'Create' : 'Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) {
      await ref
          .read(semestersProvider.notifier)
          .upsert(
            SemesterModel(
              id: existing?.id ?? _uuid.v4(),
              name: nameCtrl.text.trim(),
              startDate: startDate,
              endDate: endDate,
              isActive: existing?.isActive ?? true,
              isArchived: existing?.isArchived ?? false,
              updatedAt: DateTime.now().toUtc(),
              version: (existing?.version ?? 0) + 1,
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final semesters = ref.watch(semestersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Semester Manager')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSemesterEditor(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Term'),
      ),
      body: semesters.isEmpty
          ? const Center(child: Text('No semesters recorded yet.'))
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: semesters.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final sem = semesters[i];
                return GlassCard(
                  onTap: () => _openSemesterEditor(context, ref, sem),
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(sem.name),
                    subtitle: Text(
                      '${AppStrings.formatDate(sem.startDate)} – ${AppStrings.formatDate(sem.endDate)} · ${sem.isArchived ? "Archived" : "Active"}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Switch(
                          value: !sem.isArchived,
                          onChanged: (active) async {
                            final now = DateTime.now().toUtc();
                            if (active) {
                              for (final other in semesters) {
                                if (other.id != sem.id &&
                                    (other.isActive || !other.isArchived)) {
                                  await ref
                                      .read(semestersProvider.notifier)
                                      .upsert(
                                        SemesterModel(
                                          id: other.id,
                                          name: other.name,
                                          startDate: other.startDate,
                                          endDate: other.endDate,
                                          isActive: false,
                                          isArchived: true,
                                          updatedAt: now,
                                          version: other.version + 1,
                                        ),
                                      );
                                }
                              }
                            }
                            await ref
                                .read(semestersProvider.notifier)
                                .upsert(
                                  SemesterModel(
                                    id: sem.id,
                                    name: sem.name,
                                    startDate: sem.startDate,
                                    endDate: sem.endDate,
                                    isActive: active,
                                    isArchived: !active,
                                    updatedAt: now,
                                    version: sem.version + 1,
                                  ),
                                );
                          },
                        ),
                        IconButton(
                          tooltip: 'Delete term',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () async {
                            final ok = await showConfirmDeleteDialog(
                              context,
                              title: 'Delete Semester?',
                              message: 'Remove "${sem.name}"?',
                            );
                            if (ok) {
                              await ref
                                  .read(semestersProvider.notifier)
                                  .remove(sem.id);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

/// #96 Quick Notes — autosave, search & edit.
class QuickNotesScreen extends ConsumerStatefulWidget {
  const QuickNotesScreen({super.key});

  @override
  ConsumerState<QuickNotesScreen> createState() => _QuickNotesScreenState();
}

class _QuickNotesScreenState extends ConsumerState<QuickNotesScreen> {
  String _search = '';

  Future<void> _openNote([QuickNoteModel? existing]) async {
    final noteId = existing?.id ?? _uuid.v4();
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final bodyCtrl = TextEditingController(text: existing?.content ?? '');
    bool savedOnce = existing != null;
    Timer? debounce;

    Future<void> autosave() async {
      final t = titleCtrl.text.trim();
      final b = bodyCtrl.text.trim();
      if (t.isEmpty && b.isEmpty) {
        if (savedOnce) {
          savedOnce = false;
          await ref.read(quickNotesProvider.notifier).remove(noteId);
        }
        return;
      }
      savedOnce = true;
      await ref
          .read(quickNotesProvider.notifier)
          .upsert(
            QuickNoteModel(
              id: noteId,
              title: t.isEmpty ? 'Untitled Note' : t,
              content: b,
              subjectId: existing?.subjectId,
              tags: existing?.tags ?? const [],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
    }

    void scheduleAutosave() {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 300), () {
        autosave();
      });
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.viewInsetsOf(ctx).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FuturisticDialogHeader(
                icon: Icons.sticky_note_2_rounded,
                title: existing == null ? 'New Quick Note' : 'Edit Quick Note',
                subtitle: 'Autosaves while typing · Offline storage',
                accent: AppColors.emerald,
              ),
              const SizedBox(height: 10),
              FuturisticFormSection(
                label: 'Note Title',
                accent: AppColors.cyan,
                child: TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    hintText: 'Lecture or reminder title',
                    prefixIcon: Icon(Icons.title_rounded),
                  ),
                  onChanged: (_) => scheduleAutosave(),
                ),
              ),
              const SizedBox(height: 10),
              FuturisticFormSection(
                label: 'Notes',
                accent: AppColors.emerald,
                child: TextField(
                  controller: bodyCtrl,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    hintText: 'Lecture notes, reminders, or reviewer snippets...',
                  ),
                  onChanged: (_) {
                    setSheetState(() {});
                    scheduleAutosave();
                  },
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (bodyCtrl.text.trim().isNotEmpty)
                    TextButton.icon(
                      onPressed: () async {
                        debounce?.cancel();
                        await autosave();
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        if (!mounted) return;
                        context.push(
                          '/academic/reviewer',
                          extra: {
                            'title': titleCtrl.text.trim().isEmpty
                                ? 'Study Note'
                                : titleCtrl.text.trim(),
                            'sourceText': bodyCtrl.text,
                          },
                        );
                      },
                      icon: const Icon(Icons.auto_fix_high_rounded),
                      label: const Text('Make Reviewer'),
                    ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    icon: const Icon(Icons.check_rounded),
                    onPressed: () async {
                      debounce?.cancel();
                      await autosave();
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                    label: const Text('Done'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (debounce?.isActive ?? false) {
      debounce?.cancel();
      await autosave();
    } else {
      debounce?.cancel();
    }
  }

  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(quickNotesProvider).where((n) {
      final q = _search.trim().toLowerCase();
      return q.isEmpty ||
          n.title.toLowerCase().contains(q) ||
          n.content.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Quick Notes')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openNote(),
        icon: const Icon(Icons.note_add_rounded),
        label: const Text('New Note'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: FuturisticHeroBanner(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(
                    Icons.sticky_note_2_rounded,
                    color: AppColors.emerald,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'QUICK NOTES VAULT',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: AppColors.emerald,
                                letterSpacing: 1.1,
                              ),
                        ),
                        Text(
                          '${notes.length} Saved Note(s)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Search quick notes...',
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
          ),
          Expanded(
            child: notes.isEmpty
                ? const Center(child: Text('No notes yet.'))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    itemCount: notes.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final n = notes[i];
                      return GlassCard(
                        onTap: () => _openNote(n),
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.note_rounded,
                            color: AppColors.emerald,
                          ),
                          title: Text(n.title),
                          subtitle: Text(
                            n.content,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Copy note',
                                icon: const Icon(Icons.copy_rounded, size: 18),
                                onPressed: () {
                                  Clipboard.setData(
                                    ClipboardData(text: n.content),
                                  );
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Note copied.'),
                                    ),
                                  );
                                },
                              ),
                              IconButton(
                                tooltip: 'Send to Reviewer Maker',
                                icon: const Icon(
                                  Icons.auto_fix_high_rounded,
                                  size: 18,
                                  color: AppColors.cyan,
                                ),
                                onPressed: () => context.push(
                                  '/academic/reviewer',
                                  extra: {
                                    'title': n.title,
                                    'sourceText': n.content,
                                  },
                                ),
                              ),
                              IconButton(
                                tooltip: 'Delete note',
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () async {
                                  final ok = await showConfirmDeleteDialog(
                                    context,
                                    title: 'Delete Quick Note?',
                                    message: 'Remove "${n.title}"?',
                                  );
                                  if (ok) {
                                    await ref
                                        .read(quickNotesProvider.notifier)
                                        .remove(n.id);
                                  }
                                },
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
    );
  }
}
