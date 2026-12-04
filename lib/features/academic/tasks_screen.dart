import 'package:flutter_riverpod/flutter_riverpod.dart';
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
    final subjects = ref.read(subjectsProvider);
    String? subjectId = existing?.subjectId;
    DateTime? dueDate =
        existing?.dueDate ?? DateTime.now().add(const Duration(days: 2));
    int importance = existing?.importanceWeight ?? 3;
    int estMinutes = existing?.estimatedMinutes ?? 60;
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
                        FilledButton(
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
                          child: const Text('Save Task'),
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
      status: existing?.status ?? TaskStatus.todo,
      importanceWeight: importance,
      estimatedMinutes: estMinutes,
      subtasks: subtasks,
      recurrenceRule: recurrence == 'none' ? null : recurrence,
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
        title: const Text('SmartReschedule Proposals'),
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
      await _saveWithHistory(
        task.copyWith(
          dueDate: chosen,
          updatedAt: DateTime.now().toUtc(),
          version: task.version + 1,
        ),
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
    final prev = task;
    final completing = task.status != TaskStatus.completed;
    final next = task.copyWith(
      status: completing ? TaskStatus.completed : TaskStatus.todo,
      updatedAt: DateTime.now().toUtc(),
      version: task.version + 1,
    );
    await _saveWithHistory(next, completing ? 'completed' : 'reopened');

    // Generate next recurring instance on completion if configured
    if (completing && task.recurrenceRule != null && task.dueDate != null) {
      final delta = switch (task.recurrenceRule) {
        'daily' => const Duration(days: 1),
        'weekly' => const Duration(days: 7),
        'monthly' => const Duration(days: 30),
        _ => Duration.zero,
      };
      if (delta > Duration.zero) {
        final nextTask = TaskModel(
          id: _uuid.v4(),
          title: task.title,
          notes: task.notes,
          subjectId: task.subjectId,
          dueDate: task.dueDate!.add(delta),
          importanceWeight: task.importanceWeight,
          estimatedMinutes: task.estimatedMinutes,
          recurrenceRule: task.recurrenceRule,
          createdAt: DateTime.now().toUtc(),
          updatedAt: DateTime.now().toUtc(),
        );
        await _saveWithHistory(nextTask, 'recurring_spawned');
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(completing ? 'Task completed' : 'Task reopened'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => _saveWithHistory(prev, 'undo'),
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
      appBar: AppBar(title: const Text('Tasks & SmartPriority')),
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
                                    children: [
                                      ActionChip(
                                        label: const Text('Reschedule'),
                                        onPressed: () =>
                                            _proposeReschedule(task),
                                      ),
                                      if (task.status != TaskStatus.archived)
                                        ActionChip(
                                          label: const Text('Archive'),
                                          onPressed: () => _saveWithHistory(
                                            task.copyWith(
                                              status: TaskStatus.archived,
                                              updatedAt: DateTime.now().toUtc(),
                                            ),
                                            'archived',
                                          ),
                                        ),
                                      if (task.status != TaskStatus.trashed)
                                        ActionChip(
                                          label: const Text('Trash'),
                                          onPressed: () => _saveWithHistory(
                                            task.copyWith(
                                              status: TaskStatus.trashed,
                                              updatedAt: DateTime.now().toUtc(),
                                            ),
                                            'trashed',
                                          ),
                                        )
                                      else ...[
                                        ActionChip(
                                          label: const Text('Restore'),
                                          onPressed: () => _saveWithHistory(
                                            task.copyWith(
                                              status: TaskStatus.todo,
                                              updatedAt: DateTime.now().toUtc(),
                                            ),
                                            'restored',
                                          ),
                                        ),
                                        ActionChip(
                                          label: const Text('Delete Forever'),
                                          onPressed: () => ref
                                              .read(tasksProvider.notifier)
                                              .remove(task.id),
                                        ),
                                      ],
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
