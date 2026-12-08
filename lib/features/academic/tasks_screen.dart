import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';
import '../../domain/academic/academic_engines.dart';
import '../../domain/models/app_models.dart';

const _uuid = Uuid();

/// Academic Dashboard (#11), Task Manager (#12), SmartPriority (#13),
/// TaskBreak (#14), and SmartReschedule (#15).
class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  String _search = '';
  String _filter = 'active'; // active, completed, archived, trashed

  Color _priorityColor(TaskPriority p) {
    switch (p) {
      case TaskPriority.critical:
        return AppColors.coral;
      case TaskPriority.high:
        return AppColors.amber;
      case TaskPriority.medium:
        return AppColors.cyan;
      case TaskPriority.low:
        return AppColors.emerald;
    }
  }

  Future<void> _saveWithHistory(TaskModel next, String action) async {
    await ref.read(tasksProvider.notifier).upsert(next);
    await recordTaskHistory(ref, next, action);
  }

  Future<void> _openTaskEditor([TaskModel? existing]) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    final estCtrl = TextEditingController(
      text: '${existing?.estimatedMinutes ?? 60}',
    );
    final customSubCtrl = TextEditingController();
    final subjects = ref.read(subjectsProvider);
    String? subjectId = existing?.subjectId;
    if (subjectId != null && !subjects.any((s) => s.id == subjectId)) {
      subjectId = null;
    }
    DateTime? dueDate =
        existing?.dueDate ?? DateTime.now().add(const Duration(days: 2));
    int importance = existing?.importanceWeight ?? 3;
    int estMinutes = existing?.estimatedMinutes ?? 60;
    TaskStatus status = existing?.status ?? TaskStatus.todo;
    String recurrence = existing?.recurrenceRule ?? 'none';
    TaskPriority? override = existing?.manualPriorityOverride;
    List<SubtaskItem> subtasks = [...(existing?.subtasks ?? const [])];

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                16 + MediaQuery.viewInsetsOf(ctx).bottom,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FuturisticDialogHeader(
                      icon: existing == null
                          ? Icons.add_task_rounded
                          : Icons.edit_calendar_rounded,
                      title: existing == null
                          ? 'New Deadline / Task'
                          : 'Edit Task',
                      subtitle: 'SmartPriority scores deadlines automatically',
                      accent: AppColors.cyan,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Title *',
                        hintText: 'e.g., CS 101 Lab Report (English/Taglish supported)',
                        prefixIcon: Icon(Icons.title_rounded),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Notes / Requirements',
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (subjects.isNotEmpty)
                      DropdownButtonFormField<String?>(
                        initialValue: subjectId,
                        decoration: const InputDecoration(labelText: 'Subject'),
                        items: [
                          const DropdownMenuItem(
                            value: null,
                            child: Text('None'),
                          ),
                          ...subjects.map(
                            (s) => DropdownMenuItem(
                              value: s.id,
                              child: Text('${s.code} · ${s.title}'),
                            ),
                          ),
                        ],
                        onChanged: (v) => setModalState(() => subjectId = v),
                      ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: dueDate ?? DateTime.now(),
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
                                setModalState(() {
                                  dueDate = DateTime(
                                    picked.year,
                                    picked.month,
                                    picked.day,
                                    dueDate?.hour ?? 17,
                                    dueDate?.minute ?? 0,
                                  );
                                });
                              }
                            },
                            icon: const Icon(Icons.event_rounded),
                            label: Text(
                              dueDate == null
                                  ? 'Set Due Date'
                                  : AppStrings.formatDate(dueDate!),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final t = await showTimePicker(
                                context: ctx,
                                initialTime: TimeOfDay(
                                  hour: dueDate?.hour ?? 17,
                                  minute: dueDate?.minute ?? 0,
                                ),
                              );
                              if (t != null) {
                                final base = dueDate ?? DateTime.now();
                                setModalState(() {
                                  dueDate = DateTime(
                                    base.year,
                                    base.month,
                                    base.day,
                                    t.hour,
                                    t.minute,
                                  );
                                });
                              }
                            },
                            icon: const Icon(Icons.access_time_rounded),
                            label: Text(
                              dueDate == null
                                  ? 'Time'
                                  : '${dueDate!.hour.toString().padLeft(2, '0')}:${dueDate!.minute.toString().padLeft(2, '0')}',
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'Clear due date',
                          onPressed: () => setModalState(() => dueDate = null),
                          icon: const Icon(Icons.clear_rounded),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<int>(
                            initialValue: importance,
                            decoration: const InputDecoration(
                              labelText: 'Importance',
                            ),
                            items: [1, 2, 3, 4, 5]
                                .map(
                                  (v) => DropdownMenuItem(
                                    value: v,
                                    child: Text('Level $v / 5'),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setModalState(() => importance = v ?? 3),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: recurrence,
                            decoration: const InputDecoration(
                              labelText: 'Recurrence',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: 'none',
                                child: Text('None'),
                              ),
                              DropdownMenuItem(
                                value: 'daily',
                                child: Text('Daily'),
                              ),
                              DropdownMenuItem(
                                value: 'weekly',
                                child: Text('Weekly'),
                              ),
                              DropdownMenuItem(
                                value: 'monthly',
                                child: Text('Monthly'),
                              ),
                            ],
                            onChanged: (v) =>
                                setModalState(() => recurrence = v ?? 'none'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<TaskStatus>(
                            initialValue: status,
                            decoration: const InputDecoration(
                              labelText: 'Status',
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: TaskStatus.todo,
                                child: Text('To Do'),
                              ),
                              DropdownMenuItem(
                                value: TaskStatus.inProgress,
                                child: Text('In Progress'),
                              ),
                              DropdownMenuItem(
                                value: TaskStatus.completed,
                                child: Text('Completed'),
                              ),
                              DropdownMenuItem(
                                value: TaskStatus.archived,
                                child: Text('Archived'),
                              ),
                            ],
                            onChanged: (v) {
                              if (v != null) setModalState(() => status = v);
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: estCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'Est. Minutes',
                              prefixIcon: Icon(Icons.timer_outlined),
                            ),
                            onChanged: (v) {
                              final m = int.tryParse(v.trim());
                              if (m != null && m > 0) estMinutes = m;
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<TaskPriority?>(
                      initialValue: override,
                      decoration: const InputDecoration(
                        labelText: 'Priority Override (SmartPriority optional)',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('Auto (SmartPriority)'),
                        ),
                        ...TaskPriority.values.map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text('Force ${p.name.toUpperCase()}'),
                          ),
                        ),
                      ],
                      onChanged: (v) => setModalState(() => override = v),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Subtasks (${subtasks.length}) · TaskBreak',
                          style: Theme.of(ctx).textTheme.titleSmall,
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Apply TaskBreak template',
                          onSelected: (tpl) {
                            final steps =
                                TaskBreakTemplates.templates[tpl] ?? const [];
                            setModalState(() {
                              subtasks = [
                                ...subtasks,
                                ...steps.map(
                                  (s) => SubtaskItem(id: _uuid.v4(), title: s),
                                ),
                              ];
                            });
                          },
                          itemBuilder: (_) => TaskBreakTemplates.templates.keys
                              .map(
                                (k) => PopupMenuItem(value: k, child: Text(k)),
                              )
                              .toList(),
                          child: const Chip(
                            avatar: Icon(Icons.account_tree_rounded, size: 16),
                            label: Text('TaskBreak'),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: customSubCtrl,
                            decoration: const InputDecoration(
                              hintText: 'Add custom subtask step...',
                            ),
                            onSubmitted: (_) {
                              final txt = customSubCtrl.text.trim();
                              if (txt.isEmpty) return;
                              setModalState(() {
                                subtasks = [
                                  ...subtasks,
                                  SubtaskItem(id: _uuid.v4(), title: txt),
                                ];
                                customSubCtrl.clear();
                              });
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonalIcon(
                          onPressed: () {
                            final txt = customSubCtrl.text.trim();
                            if (txt.isEmpty) return;
                            setModalState(() {
                              subtasks = [
                                ...subtasks,
                                SubtaskItem(id: _uuid.v4(), title: txt),
                              ];
                              customSubCtrl.clear();
                            });
                          },
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Add'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (int i = 0; i < subtasks.length; i++)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: subtasks[i].done,
                        onChanged: (val) => setModalState(() {
                          subtasks[i] = subtasks[i].copyWith(
                            done: val ?? false,
                          );
                        }),
                        title: Text(subtasks[i].title),
                        secondary: IconButton(
                          tooltip: 'Remove subtask',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () =>
                              setModalState(() => subtasks.removeAt(i)),
                        ),
                      ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(false),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          icon: const Icon(Icons.check_rounded),
                          onPressed: () {
                            if (titleCtrl.text.trim().isEmpty) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text('Please enter a task title.'),
                                ),
                              );
                              return;
                            }
                            Navigator.of(ctx).pop(true);
                          },
                          label: const Text('Save Task'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (saved != true || !mounted) return;
    final now = DateTime.now().toUtc();
    final draft = TaskModel(
      id: existing?.id ?? _uuid.v4(),
      title: titleCtrl.text.trim(),
      notes: notesCtrl.text.trim(),
      subjectId: subjectId,
      dueDate: dueDate,
      status: status,
      importanceWeight: importance,
      estimatedMinutes: estMinutes,
      subtasks: subtasks,
      recurrenceRule:
          (recurrence == 'none' || status == TaskStatus.completed)
              ? null
              : recurrence,
      manualPriorityOverride: override,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      version: (existing?.version ?? 0) + 1,
    );
    final assessment = SmartPriorityEngine.evaluate(draft);
    final finalTask = draft.copyWith(priority: assessment.effectivePriority);
    await _saveWithHistory(finalTask, existing == null ? 'created' : 'edited');
  }

  Future<void> _proposeReschedule(TaskModel task) async {
    final proposals = SmartRescheduleEngine.proposeDates(
      task: task,
      existingTasks: ref.read(tasksProvider),
    );
    final chosen = await showDialog<DateTime>(
      context: context,
      builder: (ctx) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: const FuturisticDialogHeader(
          icon: Icons.event_repeat_rounded,
          title: 'SmartReschedule Proposals',
          subtitle: 'Pick a lighter upcoming slot',
          accent: AppColors.cyan,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Select a lighter date for "${task.title}":'),
            const SizedBox(height: 10),
            for (final dt in proposals)
              ListTile(
                leading: const Icon(Icons.event_available_rounded),
                title: Text(AppStrings.formatDateTime(dt)),
                onTap: () => Navigator.of(ctx).pop(dt),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (chosen != null && mounted) {
      final updated = task.copyWith(
        dueDate: chosen,
        updatedAt: DateTime.now().toUtc(),
        version: task.version + 1,
      );
      final assessment = SmartPriorityEngine.evaluate(updated);
      await _saveWithHistory(
        updated.copyWith(priority: assessment.effectivePriority),
        'rescheduled',
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Rescheduled to ${AppStrings.formatDate(chosen)}'),
          ),
        );
      }
    }
  }

  Future<void> _toggleComplete(TaskModel task) async {
    if (ref.read(preferencesProvider).hapticsEnabled) {
      HapticFeedback.lightImpact();
    }
    final prev = task;
    final completing = task.status != TaskStatus.completed;
    final next = task.copyWith(
      status: completing ? TaskStatus.completed : TaskStatus.todo,
      clearRecurrence: completing,
      updatedAt: DateTime.now().toUtc(),
      version: task.version + 1,
    );
    await _saveWithHistory(next, completing ? 'completed' : 'reopened');

    // Generate next recurring instance on completion if configured
    String? spawnedId;
    if (completing && task.recurrenceRule != null && task.dueDate != null) {
      final DateTime? nextDue = switch (task.recurrenceRule) {
        'daily' => task.dueDate!.add(const Duration(days: 1)),
        'weekly' => task.dueDate!.add(const Duration(days: 7)),
        'monthly' => () {
            final dl = task.dueDate!.toLocal();
            return DateTime(dl.year, dl.month + 1, dl.day, dl.hour, dl.minute);
          }(),
        _ => null,
      };
      if (nextDue != null) {
        final now = DateTime.now().toUtc();
        final draftNext = TaskModel(
          id: _uuid.v4(),
          title: task.title,
          notes: task.notes,
          subjectId: task.subjectId,
          dueDate: nextDue,
          manualPriorityOverride: task.manualPriorityOverride,
          importanceWeight: task.importanceWeight,
          estimatedMinutes: task.estimatedMinutes,
          subtasks: task.subtasks
              .map((s) => s.copyWith(done: false))
              .toList(),
          recurrenceRule: task.recurrenceRule,
          createdAt: now,
          updatedAt: now,
        );
        final nextTask = draftNext.copyWith(
          priority: SmartPriorityEngine.evaluate(draftNext).effectivePriority,
        );
        spawnedId = nextTask.id;
        await _saveWithHistory(nextTask, 'recurring_spawned');
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(completing ? 'Task completed' : 'Task reopened'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () async {
              await _saveWithHistory(prev, 'undo');
              if (spawnedId != null) {
                await ref.read(tasksProvider.notifier).remove(spawnedId);
              }
            },
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final allTasks = ref.watch(tasksProvider);
    final now = DateTime.now();

    final filtered =
        allTasks.where((t) {
          final matchFilter = switch (_filter) {
            'active' =>
              t.status == TaskStatus.todo || t.status == TaskStatus.inProgress,
            'completed' => t.status == TaskStatus.completed,
            'archived' => t.status == TaskStatus.archived,
            'trashed' => t.status == TaskStatus.trashed,
            _ => true,
          };
          final q = _search.trim().toLowerCase();
          final matchQuery =
              q.isEmpty ||
              t.title.toLowerCase().contains(q) ||
              t.notes.toLowerCase().contains(q);
          return matchFilter && matchQuery;
        }).toList()..sort((a, b) {
          final sa = SmartPriorityEngine.evaluate(a, now: now).score;
          final sb = SmartPriorityEngine.evaluate(b, now: now).score;
          return sb.compareTo(sa);
        });

    final overdueCount = allTasks
        .where(
          (t) =>
              (t.status == TaskStatus.todo ||
                  t.status == TaskStatus.inProgress) &&
              t.dueDate != null &&
              t.dueDate!.isBefore(now),
        )
        .length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tasks & SmartPriority'),
        actions: [
          IconButton(
            tooltip: 'Deadline Radar',
            onPressed: () => context.push('/academic/radar'),
            icon: const Icon(Icons.radar_rounded),
          ),
          IconButton(
            tooltip: 'Time Machine History',
            onPressed: () => context.push('/academic/history'),
            icon: const Icon(Icons.history_rounded),
          ),
          if (_filter == 'trashed' && filtered.isNotEmpty)
            IconButton(
              tooltip: 'Empty Trash',
              icon: const Icon(Icons.delete_sweep_rounded),
              onPressed: () async {
                final ok = await showConfirmDeleteDialog(
                  context,
                  title: 'Empty Trash?',
                  message:
                      'Permanently delete ${filtered.length} trashed task(s)?',
                  confirmLabel: 'Empty Trash',
                );
                if (!ok) return;
                for (final t in filtered) {
                  await ref.read(tasksProvider.notifier).remove(t.id);
                }
              },
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openTaskEditor(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Task'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search_rounded),
                    hintText: 'Filter tasks & notes...',
                  ),
                  onChanged: (v) => setState(() => _search = v),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final entry in [
                        ('active', 'Active'),
                        ('completed', 'Completed'),
                        ('archived', 'Archived'),
                        ('trashed', 'Trash'),
                      ]) ...[
                        ChoiceChip(
                          label: Text(entry.$2),
                          selected: _filter == entry.$1,
                          onSelected: (_) => setState(() => _filter = entry.$1),
                        ),
                        const SizedBox(width: 8),
                      ],
                      if (overdueCount > 0)
                        Chip(
                          backgroundColor: AppColors.coral.withValues(
                            alpha: 0.18,
                          ),
                          label: Text('$overdueCount overdue'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No tasks in this view. Tap "New Task" to create one.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, i) {
                      final task = filtered[i];
                      final assess = SmartPriorityEngine.evaluate(
                        task,
                        now: now,
                      );
                      final pColor = _priorityColor(assess.effectivePriority);
                      final doneSubtasks = task.subtasks
                          .where((s) => s.done)
                          .length;

                      return GlassCard(
                        onTap: () => _openTaskEditor(task),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                IconButton(
                                  tooltip: task.status == TaskStatus.completed
                                      ? 'Reopen task'
                                      : 'Mark complete',
                                  icon: Icon(
                                    task.status == TaskStatus.completed
                                        ? Icons.check_circle_rounded
                                        : Icons.radio_button_unchecked_rounded,
                                    color: pColor,
                                  ),
                                  onPressed: () => _toggleComplete(task),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        task.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                              decoration:
                                                  task.status ==
                                                      TaskStatus.completed
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                            ),
                                      ),
                                      if (task.dueDate != null)
                                        Text(
                                          AppStrings.formatDateTime(
                                            task.dueDate!,
                                          ),
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall,
                                        ),
                                    ],
                                  ),
                                ),
                                Chip(
                                  label: Text(
                                    '${assess.effectivePriority.name.toUpperCase()} (${assess.score})',
                                    style: TextStyle(
                                      color: pColor,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            Padding(
                              padding: const EdgeInsets.only(left: 48),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    assess.rationale,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                  if (task.subtasks.isNotEmpty)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: Text(
                                        'Subtasks: $doneSubtasks/${task.subtasks.length}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelMedium,
                                      ),
                                    ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      ActionChip(
                                        avatar: const Icon(
                                          Icons.event_repeat_rounded,
                                          size: 16,
                                        ),
                                        label: const Text('Reschedule'),
                                        onPressed: () =>
                                            _proposeReschedule(task),
                                      ),
                                      if (task.status != TaskStatus.archived &&
                                          task.status != TaskStatus.trashed)
                                        ActionChip(
                                          avatar: const Icon(
                                            Icons.archive_outlined,
                                            size: 16,
                                          ),
                                          label: const Text('Archive'),
                                          onPressed: () async {
                                            final prev = task;
                                            await _saveWithHistory(
                                              task.copyWith(
                                                status: TaskStatus.archived,
                                                updatedAt:
                                                    DateTime.now().toUtc(),
                                                version: task.version + 1,
                                              ),
                                              'archived',
                                            );
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    'Archived "${prev.title}"',
                                                  ),
                                                  action: SnackBarAction(
                                                    label: 'Undo',
                                                    onPressed: () =>
                                                        _saveWithHistory(
                                                          prev,
                                                          'restored',
                                                        ),
                                                  ),
                                                ),
                                              );
                                            }
                                          },
                                        ),
                                      if (task.status == TaskStatus.archived ||
                                          task.status == TaskStatus.trashed)
                                        ActionChip(
                                          avatar: const Icon(
                                            Icons.restore_rounded,
                                            size: 16,
                                          ),
                                          label: const Text('Restore'),
                                          onPressed: () => _saveWithHistory(
                                            task.copyWith(
                                              status: TaskStatus.todo,
                                              updatedAt:
                                                  DateTime.now().toUtc(),
                                              version: task.version + 1,
                                            ),
                                            'restored',
                                          ),
                                        ),
                                      if (task.status != TaskStatus.trashed)
                                        ActionChip(
                                          avatar: const Icon(
                                            Icons.delete_outline_rounded,
                                            size: 16,
                                          ),
                                          label: const Text('Trash'),
                                          onPressed: () async {
                                            final prev = task;
                                            await _saveWithHistory(
                                              task.copyWith(
                                                status: TaskStatus.trashed,
                                                updatedAt:
                                                    DateTime.now().toUtc(),
                                                version: task.version + 1,
                                              ),
                                              'trashed',
                                            );
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                SnackBar(
                                                  content: Text(
                                                    'Moved "${prev.title}" to Trash',
                                                  ),
                                                  action: SnackBarAction(
                                                    label: 'Undo',
                                                    onPressed: () =>
                                                        _saveWithHistory(
                                                          prev,
                                                          'restored',
                                                        ),
                                                  ),
                                                ),
                                              );
                                            }
                                          },
                                        )
                                      else
                                        ActionChip(
                                          avatar: const Icon(
                                            Icons.delete_forever_rounded,
                                            size: 16,
                                            color: AppColors.coral,
                                          ),
                                          label: const Text('Delete Forever'),
                                          onPressed: () async {
                                            final ok =
                                                await showConfirmDeleteDialog(
                                                  context,
                                                  title: 'Delete Forever?',
                                                  message:
                                                      'Permanently delete "${task.title}"? This cannot be undone.',
                                                  confirmLabel:
                                                      'Delete Forever',
                                                );
                                            if (ok) {
                                              await ref
                                                  .read(tasksProvider.notifier)
                                                  .remove(task.id);
                                            }
                                          },
                                        ),
                                    ],
                                  ),
                                ],
                              ),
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
