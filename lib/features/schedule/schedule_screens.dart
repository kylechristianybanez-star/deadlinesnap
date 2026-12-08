import 'dart:async';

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

String _fmtMinutes(int mins) {
  final h24 = (mins ~/ 60) % 24;
  final m = mins % 60;
  final suffix = h24 >= 12 ? 'PM' : 'AM';
  final h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
  return '$h12:${m.toString().padLeft(2, '0')} $suffix';
}

const _dayNames = ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _sunHeaders = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const _monthNames = [
  '',
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

bool _sameCalendarDay(DateTime a, DateTime b) {
  final al = a.toLocal();
  final bl = b.toLocal();
  return al.year == bl.year && al.month == bl.month && al.day == bl.day;
}

({Color color, IconData icon, String label}) _kindMeta(String kind) =>
    switch (kind) {
      'exam' => (
        color: AppColors.coral,
        icon: Icons.fact_check_rounded,
        label: 'EXAM',
      ),
      'quiz' => (
        color: AppColors.amber,
        icon: Icons.quiz_rounded,
        label: 'QUIZ',
      ),
      'event' => (
        color: AppColors.violet,
        icon: Icons.celebration_rounded,
        label: 'EVENT',
      ),
      'group_meeting' => (
        color: AppColors.violetSoft,
        icon: Icons.groups_rounded,
        label: 'MEETING',
      ),
      'study' => (
        color: AppColors.cyan,
        icon: Icons.menu_book_rounded,
        label: 'STUDY',
      ),
      _ => (
        color: AppColors.emerald,
        icon: Icons.class_rounded,
        label: 'CLASS',
      ),
    };

/// #23 ScheduleSnap, #24 SmartCalendar (Day/Week/Month), #25 ClassPulse,
/// #29 FreeTime Planner, and #31 SmartConflict.
class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  String _view = 'month'; // month, week, day
  int _selectedDay = DateTime.now().weekday;
  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  DateTime _selectedDate = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    DateTime.now().day,
  );
  String _categoryFilter = 'all'; // all, deadline, exam, quiz, event, class
  bool _showClassesOnGrid = false;

  Future<void> _addOrEditEntry([
    ScheduleEntryModel? existing,
    DateTime? prefillDate,
  ]) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final roomCtrl = TextEditingController(text: existing?.room ?? '');
    final subjects = ref.read(subjectsProvider);
    String? subjectId = existing?.subjectId;
    if (subjects.isNotEmpty &&
        subjectId != null &&
        !subjects.any((s) => s.id == subjectId)) {
      subjectId = null;
    }
    int startMin = existing?.startMinutes ?? 9 * 60;
    int endMin = existing?.endMinutes ?? 10 * 60 + 30;
    String kind = existing?.kind ?? (prefillDate != null ? 'exam' : 'class');
    bool isDated = existing != null
        ? existing.specificDate != null
        : (prefillDate != null ||
              kind == 'exam' ||
              kind == 'quiz' ||
              kind == 'event');
    DateTime chosenDate =
        existing?.specificDate?.toLocal() ?? prefillDate ?? _selectedDate;
    int day = isDated
        ? chosenDate.weekday
        : (existing?.dayOfWeek ?? _selectedDay);
    String? errorMsg;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          title: FuturisticDialogHeader(
            icon: _kindMeta(kind).icon,
            title: existing == null
                ? 'Add Calendar Event / Block'
                : 'Edit Event / Schedule',
            subtitle: 'Classes, Exams, Quizzes, Events & Meetings',
            accent: _kindMeta(kind).color,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Title *',
                    hintText: 'e.g., CS 101 Midterm Exam / Quiz 2',
                    prefixIcon: Icon(Icons.event_note_rounded),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: roomCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Room / Link',
                    prefixIcon: Icon(Icons.location_on_outlined),
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    DropdownMenuItem(value: 'exam', child: Text('Exam (Coral)')),
                    DropdownMenuItem(value: 'quiz', child: Text('Quiz (Amber)')),
                    DropdownMenuItem(
                      value: 'event',
                      child: Text('School Event (Violet)'),
                    ),
                    DropdownMenuItem(
                      value: 'group_meeting',
                      child: Text('Group Meeting'),
                    ),
                    DropdownMenuItem(value: 'class', child: Text('Class')),
                    DropdownMenuItem(
                      value: 'study',
                      child: Text('Study Session'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v == null) return;
                    setS(() {
                      kind = v;
                      if (v == 'exam' || v == 'quiz' || v == 'event') {
                        isDated = true;
                      }
                    });
                  },
                ),
                if (subjects.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: subjectId,
                    decoration: const InputDecoration(
                      labelText: 'Subject (optional)',
                      prefixIcon: Icon(Icons.book_outlined),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('No Subject'),
                      ),
                      ...subjects.map(
                        (s) => DropdownMenuItem<String?>(
                          value: s.id,
                          child: Text('${s.code} · ${s.title}'),
                        ),
                      ),
                    ],
                    onChanged: (v) => setS(() => subjectId = v),
                  ),
                ],
                const SizedBox(height: 8),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: true,
                      label: Text('Specific Date'),
                      icon: Icon(Icons.today_rounded, size: 16),
                    ),
                    ButtonSegment(
                      value: false,
                      label: Text('Weekly'),
                      icon: Icon(Icons.repeat_rounded, size: 16),
                    ),
                  ],
                  selected: {isDated},
                  onSelectionChanged: (s) => setS(() {
                    isDated = s.first;
                    if (isDated) day = chosenDate.weekday;
                  }),
                ),
                const SizedBox(height: 8),
                if (isDated)
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      icon: const Icon(Icons.calendar_today_rounded, size: 16),
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: chosenDate,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (picked != null) {
                          setS(() {
                            chosenDate = picked;
                            day = picked.weekday;
                          });
                        }
                      },
                      label: Text(
                        'Date: ${AppStrings.formatDate(chosenDate)} (${_dayNames[chosenDate.weekday]})',
                      ),
                    ),
                  )
                else
                  DropdownButtonFormField<int>(
                    initialValue: day,
                    decoration: const InputDecoration(labelText: 'Day of Week'),
                    items: [
                      for (int d = 1; d <= 7; d++)
                        DropdownMenuItem(value: d, child: Text(_dayNames[d])),
                    ],
                    onChanged: (v) => setS(() => day = v ?? 1),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.schedule_rounded, size: 16),
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay(
                              hour: startMin ~/ 60,
                              minute: startMin % 60,
                            ),
                          );
                          if (picked != null) {
                            setS(
                              () => startMin = picked.hour * 60 + picked.minute,
                            );
                          }
                        },
                        label: Text('Start: ${_fmtMinutes(startMin)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.schedule_rounded, size: 16),
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay(
                              hour: endMin ~/ 60,
                              minute: endMin % 60,
                            ),
                          );
                          if (picked != null) {
                            setS(
                              () => endMin = picked.hour * 60 + picked.minute,
                            );
                          }
                        },
                        label: Text('End: ${_fmtMinutes(endMin)}'),
                      ),
                    ),
                  ],
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errorMsg!,
                    style: const TextStyle(color: AppColors.coral, fontSize: 12),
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
                if (titleCtrl.text.trim().isEmpty) {
                  setS(() => errorMsg = 'Please enter a title.');
                  return;
                }
                if (endMin <= startMin) {
                  setS(() => errorMsg = 'End time must be after start time.');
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
      final dateOnly = isDated
          ? DateTime(chosenDate.year, chosenDate.month, chosenDate.day)
          : null;
      await ref
          .read(schedulesProvider.notifier)
          .upsert(
            ScheduleEntryModel(
              id: existing?.id ?? _uuid.v4(),
              title: titleCtrl.text.trim(),
              subjectId: subjectId,
              dayOfWeek: dateOnly?.weekday ?? day,
              startMinutes: startMin,
              endMinutes: endMin,
              room: roomCtrl.text.trim(),
              kind: kind,
              specificDate: dateOnly,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
      if (dateOnly != null && mounted) {
        setState(() {
          _selectedDate = dateOnly;
          _focusedMonth = DateTime(dateOnly.year, dateOnly.month);
        });
      }
    }
  }

  Future<void> _addQuickDeadline(DateTime date) async {
    final titleCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    TaskPriority priority = TaskPriority.high;
    TimeOfDay dueTime = const TimeOfDay(hour: 23, minute: 59);
    String? errorMsg;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          title: FuturisticDialogHeader(
            icon: Icons.add_task_rounded,
            title: 'Add Deadline',
            subtitle: AppStrings.formatDate(date),
            accent: AppColors.cyan,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Task / Deadline Title *',
                    hintText: 'e.g., Submit Lab Report 4',
                    prefixIcon: Icon(Icons.assignment_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  icon: const Icon(Icons.access_time_rounded, size: 16),
                  onPressed: () async {
                    final picked = await showTimePicker(
                      context: ctx,
                      initialTime: dueTime,
                    );
                    if (picked != null) setS(() => dueTime = picked);
                  },
                  label: Text(
                    'Due Time: ${_fmtMinutes(dueTime.hour * 60 + dueTime.minute)}',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in TaskPriority.values)
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(p.name.toUpperCase()),
                        selected: priority == p,
                        onSelected: (_) => setS(() => priority = p),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Notes (optional)',
                  ),
                ),
                if (errorMsg != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    errorMsg!,
                    style: const TextStyle(color: AppColors.coral, fontSize: 12),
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
                if (titleCtrl.text.trim().isEmpty) {
                  setS(() => errorMsg = 'Enter a deadline title.');
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              label: const Text('Save Deadline'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && mounted) {
      if (ref.read(preferencesProvider).hapticsEnabled) {
        HapticFeedback.lightImpact();
      }
      final now = DateTime.now().toUtc();
      final due = DateTime(
        date.year,
        date.month,
        date.day,
        dueTime.hour,
        dueTime.minute,
      );
      final newTask = TaskModel(
        id: _uuid.v4(),
        title: titleCtrl.text.trim(),
        notes: notesCtrl.text.trim(),
        dueDate: due,
        priority: priority,
        manualPriorityOverride: priority,
        createdAt: now,
        updatedAt: now,
      );
      await ref.read(tasksProvider.notifier).upsert(newTask);
      await recordTaskHistory(ref, newTask, 'created');
    }
  }

  /// #23 ScheduleSnap — parse pasted timetable lines into editable imports.
  Future<void> _openScheduleSnapImport() async {
    final textCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: const FuturisticDialogHeader(
          icon: Icons.playlist_add_rounded,
          title: 'ScheduleSnap Timetable Import',
          subtitle: 'Paste timetable rows to add automatically',
          accent: AppColors.cyan,
        ),
        content: TextField(
          controller: textCtrl,
          maxLines: 6,
          decoration: const InputDecoration(
            hintText: 'One entry per line, e.g.:\nMon 08:00-09:30 CS101 Rm 302\nWed 13:00-14:30 MATH21',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final lines = textCtrl.text.split('\n');
              int imported = 0;
              int skipped = 0;
              final dayMap = {
                'mon': 1,
                'tue': 2,
                'wed': 3,
                'thu': 4,
                'fri': 5,
                'sat': 6,
                'sun': 7,
              };
              final regex = RegExp(
                r'^(Mon|Tue|Wed|Thu|Fri|Sat|Sun)\s+(\d{1,2}):(\d{2})\s*-\s*(\d{1,2}):(\d{2})\s+(.+)$',
                caseSensitive: false,
              );
              for (final raw in lines) {
                final trimmed = raw.trim();
                if (trimmed.isEmpty) continue;
                final m = regex.firstMatch(trimmed);
                if (m == null) {
                  skipped++;
                  continue;
                }
                final day = dayMap[m.group(1)!.toLowerCase()] ?? 1;
                final sh = int.parse(m.group(2)!);
                final sm = int.parse(m.group(3)!);
                final eh = int.parse(m.group(4)!);
                final em = int.parse(m.group(5)!);
                if (sh < 0 ||
                    sh >= 24 ||
                    sm < 0 ||
                    sm >= 60 ||
                    eh < 0 ||
                    eh >= 24 ||
                    em < 0 ||
                    em >= 60) {
                  skipped++;
                  continue;
                }
                final start = sh * 60 + sm;
                final end = eh * 60 + em;
                final title = m.group(6)!.trim();
                if (end > start && title.isNotEmpty) {
                  await ref
                      .read(schedulesProvider.notifier)
                      .upsert(
                        ScheduleEntryModel(
                          id: _uuid.v4(),
                          title: title,
                          dayOfWeek: day,
                          startMinutes: start,
                          endMinutes: end,
                          updatedAt: DateTime.now().toUtc(),
                        ),
                      );
                  imported++;
                } else {
                  skipped++;
                }
              }
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Imported $imported schedule block(s)${skipped > 0 ? ' ($skipped skipped)' : ''}.',
                      ),
                    ),
                  );
                }
              }
            },
            child: const Text('Import'),
          ),
        ],
      ),
    );
  }

  bool _matchesCategoryFilter(String kindOrTask) {
    if (_categoryFilter == 'all') return true;
    if (_categoryFilter == 'deadline') return kindOrTask == 'deadline';
    if (_categoryFilter == 'exam') return kindOrTask == 'exam';
    if (_categoryFilter == 'quiz') return kindOrTask == 'quiz';
    if (_categoryFilter == 'event') {
      return kindOrTask == 'event' || kindOrTask == 'group_meeting';
    }
    if (_categoryFilter == 'class') {
      return kindOrTask == 'class' || kindOrTask == 'study';
    }
    return true;
  }

  List<Color> _dotsForDay(
    DateTime day,
    List<TaskModel> tasks,
    List<ScheduleEntryModel> entries,
  ) {
    final dots = <Color>[];
    bool matchesDay(ScheduleEntryModel e) =>
        (e.specificDate != null && _sameCalendarDay(e.specificDate!, day)) ||
        (e.specificDate == null && e.dayOfWeek == day.weekday);
    final hasExam =
        _matchesCategoryFilter('exam') &&
        entries.any((e) => e.kind == 'exam' && matchesDay(e));
    final hasQuiz =
        _matchesCategoryFilter('quiz') &&
        entries.any((e) => e.kind == 'quiz' && matchesDay(e));
    final hasDeadline =
        _matchesCategoryFilter('deadline') &&
        tasks.any(
          (t) =>
              t.dueDate != null &&
              t.status != TaskStatus.archived &&
              t.status != TaskStatus.trashed &&
              _sameCalendarDay(t.dueDate!, day),
        );
    final hasEvent =
        _matchesCategoryFilter('event') &&
        entries.any(
          (e) =>
              (e.kind == 'event' || e.kind == 'group_meeting') &&
              matchesDay(e),
        );
    final hasClass =
        (_showClassesOnGrid || _categoryFilter == 'class') &&
        _matchesCategoryFilter('class') &&
        entries.any(
          (e) => (e.kind == 'class' || e.kind == 'study') && matchesDay(e),
        );

    if (hasExam) dots.add(AppColors.coral);
    if (hasQuiz) dots.add(AppColors.amber);
    if (hasDeadline) dots.add(AppColors.cyan);
    if (hasEvent) dots.add(AppColors.violetSoft);
    if (hasClass) dots.add(AppColors.emerald);
    return dots;
  }

  Widget _buildMonthCalendarSection(
    BuildContext context,
    List<TaskModel> tasks,
    List<ScheduleEntryModel> entries,
    DateTime now,
    bool animate,
  ) {
    final firstOfMonth = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final daysInMonth = DateTime(
      _focusedMonth.year,
      _focusedMonth.month + 1,
      0,
    ).day;
    final leadingBlanks = firstOfMonth.weekday % 7; // Sun=0 .. Sat=6
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;

    final dayTasks =
        tasks
            .where(
              (t) =>
                  t.dueDate != null &&
                  t.status != TaskStatus.archived &&
                  t.status != TaskStatus.trashed &&
                  _sameCalendarDay(t.dueDate!, _selectedDate) &&
                  _matchesCategoryFilter('deadline'),
            )
            .toList()
          ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));

    final datedEntries =
        entries
            .where(
              (e) =>
                  e.specificDate != null &&
                  _sameCalendarDay(e.specificDate!, _selectedDate) &&
                  _matchesCategoryFilter(e.kind),
            )
            .toList()
          ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

    final recurringEntries =
        entries
            .where(
              (e) =>
                  e.specificDate == null &&
                  e.dayOfWeek == _selectedDate.weekday &&
                  _matchesCategoryFilter(e.kind),
            )
            .toList()
          ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

    final agendaCount =
        dayTasks.length + datedEntries.length + recurringEntries.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filter chips + optional class dots toggle
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final f in const [
              ('all', 'All', AppColors.cyan),
              ('deadline', 'Deadlines', AppColors.cyan),
              ('exam', 'Exams', AppColors.coral),
              ('quiz', 'Quizzes', AppColors.amber),
              ('event', 'Events', AppColors.violetSoft),
              ('class', 'Classes', AppColors.emerald),
            ])
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                avatar: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: f.$3,
                    shape: BoxShape.circle,
                  ),
                ),
                label: Text(f.$2),
                selected: _categoryFilter == f.$1,
                onSelected: (_) => setState(() => _categoryFilter = f.$1),
              ),
            FilterChip(
              visualDensity: VisualDensity.compact,
              label: const Text('Show Classes'),
              selected: _showClassesOnGrid,
              onSelected: (v) => setState(() => _showClassesOnGrid = v),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GlassCard(
          borderColor: AppColors.cyan.withValues(alpha: 0.35),
          glowColor: AppColors.cyan,
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous Month',
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: () => setState(() {
                      _focusedMonth = DateTime(
                        _focusedMonth.year,
                        _focusedMonth.month - 1,
                      );
                    }),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        '${_monthNames[_focusedMonth.month]} ${_focusedMonth.year}',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _focusedMonth = DateTime(now.year, now.month);
                      _selectedDate = DateTime(now.year, now.month, now.day);
                    }),
                    child: const Text('Today'),
                  ),
                  IconButton(
                    tooltip: 'Next Month',
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: () => setState(() {
                      _focusedMonth = DateTime(
                        _focusedMonth.year,
                        _focusedMonth.month + 1,
                      );
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final h in _sunHeaders)
                    Expanded(
                      child: Center(
                        child: Text(
                          h,
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(color: AppColors.slateMuted),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              AnimatedSwitcher(
                duration: Duration(milliseconds: animate ? 220 : 0),
                child: GridView.builder(
                  key: ValueKey(
                    '${_focusedMonth.year}-${_focusedMonth.month}-$_categoryFilter-$_showClassesOnGrid',
                  ),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: totalCells,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    childAspectRatio: 0.88,
                  ),
                  itemBuilder: (context, index) {
                    final dayNum = index - leadingBlanks + 1;
                    if (dayNum < 1 || dayNum > daysInMonth) {
                      return const SizedBox.shrink();
                    }
                    final cellDate = DateTime(
                      _focusedMonth.year,
                      _focusedMonth.month,
                      dayNum,
                    );
                    final isSelected = _sameCalendarDay(
                      cellDate,
                      _selectedDate,
                    );
                    final isToday = _sameCalendarDay(cellDate, now);
                    final dots = _dotsForDay(cellDate, tasks, entries);
                    final isHeavy =
                        dots.contains(AppColors.coral) || dots.length >= 3;

                    return GestureDetector(
                      onTap: () => setState(() {
                        _selectedDate = cellDate;
                        _selectedDay = cellDate.weekday;
                      }),
                      child: AnimatedContainer(
                        duration: Duration(milliseconds: animate ? 180 : 0),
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
                              : (isHeavy
                                    ? AppColors.coral.withValues(alpha: 0.1)
                                    : AppColors.midnightElevated.withValues(
                                        alpha: 0.35,
                                      )),
                          border: Border.all(
                            color: isSelected
                                ? Colors.white.withValues(alpha: 0.85)
                                : (isToday
                                      ? AppColors.cyan
                                      : (isHeavy
                                            ? AppColors.coral.withValues(
                                                alpha: 0.45,
                                              )
                                            : Colors.white12)),
                            width: isToday || isSelected ? 1.5 : 1.0,
                          ),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: AppColors.cyan.withValues(
                                      alpha: 0.35,
                                    ),
                                    blurRadius: 10,
                                  ),
                                ]
                              : null,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '$dayNum',
                              style: TextStyle(
                                fontWeight: (isSelected || isToday)
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                fontSize: 13,
                                color: isSelected
                                    ? Colors.white
                                    : (isToday ? AppColors.cyan : null),
                              ),
                            ),
                            const SizedBox(height: 4),
                            SizedBox(
                              height: 6,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (final dot in dots.take(4))
                                    Container(
                                      width: 5,
                                      height: 5,
                                      margin: const EdgeInsets.symmetric(
                                        horizontal: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isSelected ? Colors.white : dot,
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
        ),
        const SizedBox(height: 12),
        AnimatedSwitcher(
          duration: Duration(milliseconds: animate ? 220 : 0),
          child: GlassCard(
            key: ValueKey(
              'agenda-${_selectedDate.year}-${_selectedDate.month}-${_selectedDate.day}-$_categoryFilter-$agendaCount',
            ),
            borderColor: AppColors.violet.withValues(alpha: 0.38),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.event_note_rounded,
                          color: AppColors.cyan,
                          size: 19,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${_dayNames[_selectedDate.weekday]}, ${AppStrings.formatDate(_selectedDate)} ($agendaCount)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () =>
                              _addOrEditEntry(null, _selectedDate),
                          icon: const Icon(Icons.quiz_rounded, size: 15),
                          label: const Text('+ Quiz/Exam/Event'),
                        ),
                        FilledButton.tonalIcon(
                          onPressed: () => _addQuickDeadline(_selectedDate),
                          icon: const Icon(Icons.add_task_rounded, size: 15),
                          label: const Text('+ Deadline'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (agendaCount == 0)
                  Text(
                    'No deadlines, quizzes, exams, or events on this date. Use the buttons above to schedule one.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                else ...[
                  for (final t in dayTasks)
                    Builder(
                      builder: (context) {
                        final isDone = t.status == TaskStatus.completed;
                        final isOverdue =
                            !isDone &&
                            t.dueDate != null &&
                            t.dueDate!.isBefore(now);
                        final accent = isDone
                            ? AppColors.emerald
                            : (isOverdue ? AppColors.coral : AppColors.cyan);
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: accent.withValues(alpha: 0.35),
                              ),
                            ),
                            child: ListTile(
                              dense: true,
                              leading: Checkbox(
                                value: isDone,
                                onChanged: (v) async {
                                  if (ref
                                      .read(preferencesProvider)
                                      .hapticsEnabled) {
                                    HapticFeedback.lightImpact();
                                  }
                                  final completing = v == true;
                                  final nowUtc = DateTime.now().toUtc();
                                  final next = t.copyWith(
                                    status: completing
                                        ? TaskStatus.completed
                                        : TaskStatus.todo,
                                    clearRecurrence: completing,
                                    updatedAt: nowUtc,
                                    version: t.version + 1,
                                  );
                                  await ref
                                      .read(tasksProvider.notifier)
                                      .upsert(next);
                                  await recordTaskHistory(
                                    ref,
                                    next,
                                    completing ? 'completed' : 'reopened',
                                  );
                                  if (completing &&
                                      t.recurrenceRule != null &&
                                      t.dueDate != null) {
                                    final DateTime? nextDue = switch (
                                      t.recurrenceRule
                                    ) {
                                      'daily' => t.dueDate!.add(
                                        const Duration(days: 1),
                                      ),
                                      'weekly' => t.dueDate!.add(
                                        const Duration(days: 7),
                                      ),
                                      'monthly' => () {
                                        final dl = t.dueDate!.toLocal();
                                        return DateTime(
                                          dl.year,
                                          dl.month + 1,
                                          dl.day,
                                          dl.hour,
                                          dl.minute,
                                        );
                                      }(),
                                      _ => null,
                                    };
                                    if (nextDue != null) {
                                      final draftNext = TaskModel(
                                        id: _uuid.v4(),
                                        title: t.title,
                                        notes: t.notes,
                                        subjectId: t.subjectId,
                                        dueDate: nextDue,
                                        manualPriorityOverride:
                                            t.manualPriorityOverride,
                                        importanceWeight: t.importanceWeight,
                                        estimatedMinutes: t.estimatedMinutes,
                                        subtasks: t.subtasks
                                            .map(
                                              (s) => s.copyWith(done: false),
                                            )
                                            .toList(),
                                        recurrenceRule: t.recurrenceRule,
                                        createdAt: nowUtc,
                                        updatedAt: nowUtc,
                                      );
                                      final nextTask = draftNext.copyWith(
                                        priority: SmartPriorityEngine.evaluate(
                                          draftNext,
                                        ).effectivePriority,
                                      );
                                      await ref
                                          .read(tasksProvider.notifier)
                                          .upsert(nextTask);
                                      await recordTaskHistory(
                                        ref,
                                        nextTask,
                                        'recurring_spawned',
                                      );
                                    }
                                  }
                                },
                              ),
                              title: Text(
                                t.title,
                                style: TextStyle(
                                  decoration: isDone
                                      ? TextDecoration.lineThrough
                                      : null,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                'DEADLINE · ${t.priority.name.toUpperCase()}${isOverdue ? ' · OVERDUE' : ''}',
                                style: TextStyle(color: accent, fontSize: 12),
                              ),
                              trailing: const Icon(Icons.chevron_right_rounded),
                              onTap: () => context.push('/academic/tasks'),
                            ),
                          ),
                        );
                      },
                    ),
                  for (final e in [...datedEntries, ...recurringEntries])
                    Builder(
                      builder: (context) {
                        final meta = _kindMeta(e.kind);
                        final recurLabel = e.specificDate == null
                            ? 'Weekly ${ _dayNames[e.dayOfWeek] }'
                            : meta.label;
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            decoration: BoxDecoration(
                              color: meta.color.withValues(alpha: 0.09),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: meta.color.withValues(alpha: 0.35),
                              ),
                            ),
                            child: ListTile(
                              dense: true,
                              leading: CircleAvatar(
                                radius: 16,
                                backgroundColor:
                                    meta.color.withValues(alpha: 0.2),
                                child: Icon(
                                  meta.icon,
                                  size: 16,
                                  color: meta.color,
                                ),
                              ),
                              title: Text(
                                e.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '$recurLabel · ${_fmtMinutes(e.startMinutes)} – ${_fmtMinutes(e.endMinutes)}${e.room.isEmpty ? '' : ' · ${e.room}'}',
                              ),
                              onTap: () => _addOrEditEntry(e),
                              trailing: IconButton(
                                tooltip: 'Remove entry',
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 19,
                                ),
                                onPressed: () async {
                                  final ok = await showConfirmDeleteDialog(
                                    context,
                                    title: 'Remove Calendar Entry?',
                                    message: 'Remove "${e.title}"?',
                                  );
                                  if (ok) {
                                    await ref
                                        .read(schedulesProvider.notifier)
                                        .remove(e.id);
                                  }
                                },
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesProvider);
    final animate = !prefs.performanceMode;
    final entries = ref.watch(schedulesProvider);
    final tasks = ref.watch(tasksProvider);
    final conflicts = SmartConflictDetector.detect(entries);

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final nowMin = now.hour * 60 + now.minute;
    final weekMonday = todayStart.subtract(Duration(days: now.weekday - 1));
    final targetDayDate = weekMonday.add(Duration(days: _selectedDay - 1));
    final freeSlots = FreeTimePlanner.findSlots(
      dayOfWeek: _view == 'month' ? _selectedDate.weekday : _selectedDay,
      schedule: entries,
      targetDate: _view == 'month' ? _selectedDate : targetDayDate,
    );
    final todayClasses =
        entries
            .where(
              (e) =>
                  ((e.specificDate != null &&
                          _sameCalendarDay(e.specificDate!, now)) ||
                      (e.specificDate == null && e.dayOfWeek == now.weekday)) &&
                  e.endMinutes > nowMin,
            )
            .toList()
          ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    final nextClass = todayClasses.isNotEmpty ? todayClasses.first : null;

    final upcomingExamsOrQuizzes =
        entries.where((e) {
            if (e.kind != 'exam' && e.kind != 'quiz') return false;
            if (e.specificDate == null) return false;
            final sd = e.specificDate!.toLocal();
            final sdDay = DateTime(sd.year, sd.month, sd.day);
            if (sdDay.isBefore(todayStart)) return false;
            if (_sameCalendarDay(sd, now) && e.endMinutes <= nowMin) {
              return false;
            }
            return true;
          }).toList()
          ..sort((a, b) {
            final cmp = a.specificDate!.compareTo(b.specificDate!);
            return cmp != 0 ? cmp : a.startMinutes.compareTo(b.startMinutes);
          });

    final monthDeadlinesCount = tasks
        .where(
          (t) =>
              t.dueDate != null &&
              t.status != TaskStatus.completed &&
              t.status != TaskStatus.archived &&
              t.status != TaskStatus.trashed &&
              t.dueDate!.toLocal().year == _focusedMonth.year &&
              t.dueDate!.toLocal().month == _focusedMonth.month,
        )
        .length;
    final monthSpecialCount = entries
        .where(
          (e) =>
              e.specificDate != null &&
              e.specificDate!.toLocal().year == _focusedMonth.year &&
              e.specificDate!.toLocal().month == _focusedMonth.month,
        )
        .length;

    final visibleEntries = _view == 'day'
        ? entries
              .where(
                (e) => e.specificDate == null
                    ? e.dayOfWeek == _selectedDay
                    : _sameCalendarDay(e.specificDate!, targetDayDate),
              )
              .toList()
        : entries
              .where(
                (e) =>
                    e.specificDate == null ||
                    !e.specificDate!.toLocal().isBefore(todayStart),
              )
              .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('SmartCalendar & Schedule'),
        actions: [
          IconButton(
            tooltip: 'Campus Mode',
            onPressed: () => context.push('/academic/campus'),
            icon: const Icon(Icons.backpack_rounded),
          ),
          IconButton(
            tooltip: 'What-If Planner',
            onPressed: () => context.push('/academic/whatif'),
            icon: const Icon(Icons.science_rounded),
          ),
          IconButton(
            tooltip: 'ScheduleSnap Import',
            onPressed: _openScheduleSnapImport,
            icon: const Icon(Icons.playlist_add_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addOrEditEntry(null, _view == 'month' ? _selectedDate : null),
        icon: const Icon(Icons.add_rounded),
        label: Text(_view == 'month' ? 'Add Event' : 'Add Block'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          AnimatedReveal(
            index: 0,
            enabled: animate,
            child: FuturisticHeroBanner(
              colors: const [
                Color(0xFF1E1B4B),
                Color(0xFF0E7490),
                Color(0xFF312E81),
              ],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.calendar_month_rounded,
                        color: AppColors.cyan,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'MASTER ACADEMIC CALENDAR',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.cyan,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    upcomingExamsOrQuizzes.isNotEmpty
                        ? () {
                            final first = upcomingExamsOrQuizzes.first;
                            final sd = first.specificDate!.toLocal();
                            final sdDay = DateTime(sd.year, sd.month, sd.day);
                            final daysDiff = sdDay
                                .difference(todayStart)
                                .inDays;
                            final whenLabel = daysDiff == 0
                                ? 'Today'
                                : 'in ${daysDiff}d';
                            return 'Next: ${first.title} $whenLabel';
                          }()
                        : '$monthDeadlinesCount deadlines · $monthSpecialCount exams/quizzes/events this month',
                    style: Theme.of(
                      context,
                    ).textTheme.titleMedium?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(
                        Icons.bolt_rounded,
                        color: AppColors.amber,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          nextClass == null
                              ? 'ClassPulse: No more classes remaining today.'
                              : (nextClass.startMinutes <= nowMin
                                    ? 'ClassPulse: "${nextClass.title}" in progress until ${_fmtMinutes(nextClass.endMinutes)}'
                                    : 'ClassPulse: "${nextClass.title}" in ${nextClass.startMinutes - nowMin}m (${_fmtMinutes(nextClass.startMinutes)})'),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (conflicts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GlassCard(
                borderColor: AppColors.coral,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SmartConflict Alert (${conflicts.length})',
                      style: Theme.of(context).textTheme.titleSmall
                          ?.copyWith(color: AppColors.coral),
                    ),
                    for (final c in conflicts)
                      Text(
                        '${_dayNames[c.first.dayOfWeek]}: "${c.first.title}" overlaps "${c.second.title}" (${c.overlapMinutes}m)',
                      ),
                  ],
                ),
              ),
            ),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'month', label: Text('Month')),
              ButtonSegment(value: 'week', label: Text('Week')),
              ButtonSegment(value: 'day', label: Text('Day')),
            ],
            selected: {_view},
            onSelectionChanged: (s) => setState(() => _view = s.first),
          ),
          const SizedBox(height: 10),
          if (_view != 'month') ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (int d = 1; d <= 7; d++) ...[
                    ChoiceChip(
                      label: Text(_dayNames[d]),
                      selected: _selectedDay == d,
                      onSelected: (_) => setState(() => _selectedDay = d),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_view == 'month')
            _buildMonthCalendarSection(context, tasks, entries, now, animate)
          else ...[
            if (visibleEntries.isEmpty)
              const GlassCard(
                child: Text('No classes scheduled for this view.'),
              )
            else
              for (final e in visibleEntries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: GlassCard(
                    onTap: () => _addOrEditEntry(e),
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor:
                            _kindMeta(e.kind).color.withValues(alpha: 0.18),
                        child: Icon(
                          _kindMeta(e.kind).icon,
                          color: _kindMeta(e.kind).color,
                          size: 18,
                        ),
                      ),
                      title: Text(
                        e.specificDate != null
                            ? '${AppStrings.formatDate(e.specificDate!)} · ${e.title}'
                            : '${_dayNames[e.dayOfWeek]} · ${e.title}',
                      ),
                      subtitle: Text(
                        '${_kindMeta(e.kind).label} · ${_fmtMinutes(e.startMinutes)} – ${_fmtMinutes(e.endMinutes)}${e.room.isEmpty ? '' : ' · ${e.room}'}',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Edit block',
                            icon: const Icon(Icons.edit_rounded),
                            onPressed: () => _addOrEditEntry(e),
                          ),
                          IconButton(
                            tooltip: 'Remove schedule entry',
                            icon: const Icon(Icons.delete_outline_rounded),
                            onPressed: () async {
                              final ok = await showConfirmDeleteDialog(
                                context,
                                title: 'Remove Schedule Block?',
                                message: 'Remove "${e.title}"?',
                              );
                              if (ok) {
                                await ref
                                    .read(schedulesProvider.notifier)
                                    .remove(e.id);
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            const SizedBox(height: 10),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'FreeTime Planner (${_dayNames[_selectedDay]} · Sleep 10PM-7AM Protected)',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  if (freeSlots.isEmpty)
                    const Text('No >=30m free slots available.')
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: freeSlots
                          .map(
                            (s) => Chip(
                              label: Text(
                                '${_fmtMinutes(s.startMinutes)}-${_fmtMinutes(s.endMinutes)} (${s.durationMinutes}m)',
                              ),
                            ),
                          )
                          .toList(),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// #26 Campus Mode (zero location tracking) & #27 SchoolReady tomorrow checklist.
class CampusModeScreen extends ConsumerStatefulWidget {
  const CampusModeScreen({super.key});

  @override
  ConsumerState<CampusModeScreen> createState() => _CampusModeScreenState();
}

class _CampusModeScreenState extends ConsumerState<CampusModeScreen> {
  final Set<String> _packedItems = {};

  static String _tomorrowKey() {
    final now = DateTime.now();
    final t = DateTime(now.year, now.month, now.day + 1);
    return '${t.year}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _loadPackedState();
  }

  Future<void> _loadPackedState() async {
    final rec = await ref
        .read(appDatabaseProvider)
        .getRecord(StorageStores.preferences, 'campus_pack_state');
    if (!mounted) return;
    final key = _tomorrowKey();
    setState(() {
      _packedItems.clear();
      if (rec != null && rec['dateKey'] == key) {
        final raw = (rec['items'] as List?)?.whereType<String>() ?? const [];
        _packedItems.addAll(raw);
      }
    });
  }

  Future<void> _togglePacked(String id, bool? checked) async {
    setState(() {
      checked == true ? _packedItems.add(id) : _packedItems.remove(id);
    });
    await ref.read(appDatabaseProvider).putRecord(
      StorageStores.preferences,
      'campus_pack_state',
      {
        'id': 'campus_pack_state',
        'dateKey': _tomorrowKey(),
        'items': _packedItems.toList(),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(dataEpochProvider, (_, _) => _loadPackedState());
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final schedules = ref.watch(schedulesProvider);
    final subjects = ref.watch(subjectsProvider);
    final tasks = ref.watch(tasksProvider);

    final tomorrowClasses =
        schedules
            .where(
              (s) =>
                  (s.specificDate != null &&
                      _sameCalendarDay(s.specificDate!, tomorrow)) ||
                  (s.specificDate == null && s.dayOfWeek == tomorrow.weekday),
            )
            .toList()
          ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

    final tomorrowSubjectIds = {
      for (final c in tomorrowClasses)
        if (c.subjectId != null) c.subjectId!,
    };
    final tomorrowSubjects = tomorrowClasses.isEmpty
        ? const <SubjectModel>[]
        : (tomorrowSubjectIds.isNotEmpty
              ? subjects
                    .where((s) => tomorrowSubjectIds.contains(s.id))
                    .toList()
              : subjects.where((s) {
                  final tText = tomorrowClasses
                      .map((c) => c.title.toLowerCase())
                      .join(' ');
                  return tText.contains(s.code.toLowerCase()) ||
                      tText.contains(s.title.toLowerCase());
                }).toList());
    final packSubjects = tomorrowSubjects
        .where((s) => s.materials.isNotEmpty)
        .toList();

    final tomorrowTasks = tasks
        .where(
          (t) =>
              t.status != TaskStatus.completed &&
              t.status != TaskStatus.archived &&
              t.status != TaskStatus.trashed &&
              t.dueDate != null &&
              _sameCalendarDay(t.dueDate!, tomorrow),
        )
        .toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Campus Mode & SchoolReady')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const GlassCard(
            child: Row(
              children: [
                Icon(Icons.privacy_tip_outlined, color: AppColors.emerald),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Schedule-only Campus Mode: Uses your timetable and subject checklists with zero GPS or location tracking.',
                  ),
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
                  'SchoolReady for Tomorrow (${_dayNames[tomorrow.weekday]})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text('Classes (${tomorrowClasses.length}):'),
                if (tomorrowClasses.isEmpty)
                  const Text('• No classes scheduled tomorrow.')
                else
                  for (final c in tomorrowClasses)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: _packedItems.contains('cls_${c.id}'),
                      onChanged: (v) => _togglePacked('cls_${c.id}', v),
                      title: Text(
                        '${_fmtMinutes(c.startMinutes)}: ${c.title} ${c.room}',
                      ),
                    ),
                const SizedBox(height: 8),
                Text('Deadlines Due Tomorrow (${tomorrowTasks.length}):'),
                if (tomorrowTasks.isEmpty)
                  const Text('• No tasks due tomorrow.')
                else
                  for (final t in tomorrowTasks)
                    CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: _packedItems.contains('tsk_${t.id}'),
                      onChanged: (v) => _togglePacked('tsk_${t.id}', v),
                      title: Text(t.title),
                    ),
                if (packSubjects.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('SmartPack Materials:'),
                  for (final sub in packSubjects)
                    for (final m in sub.materials)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: _packedItems.contains('mat_${sub.id}_$m'),
                        onChanged: (v) => _togglePacked('mat_${sub.id}_$m', v),
                        title: Text('${sub.code}: $m'),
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

/// #30 What-If Planner — non-destructive schedule scenario sandbox.
class WhatIfPlannerScreen extends ConsumerStatefulWidget {
  const WhatIfPlannerScreen({super.key});

  @override
  ConsumerState<WhatIfPlannerScreen> createState() =>
      _WhatIfPlannerScreenState();
}

class _WhatIfPlannerScreenState extends ConsumerState<WhatIfPlannerScreen> {
  final List<ScheduleEntryModel> _sandboxAdds = [];
  int _testDay = 1;
  int _testStart = 10 * 60;
  int _testEnd = 11 * 60 + 30;
  final _titleCtrl = TextEditingController(text: 'Extra Review Block');

  @override
  void dispose() {
    _titleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final real = ref.watch(schedulesProvider);
    final combined = [...real, ..._sandboxAdds];
    final conflicts = SmartConflictDetector.detect(combined);

    return Scaffold(
      appBar: AppBar(title: const Text('What-If Schedule Planner')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Test hypothetical schedule blocks safely without altering your saved timetable.',
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Hypothetical Block',
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: _testDay,
                  decoration: const InputDecoration(labelText: 'Day'),
                  items: [
                    for (int d = 1; d <= 7; d++)
                      DropdownMenuItem(value: d, child: Text(_dayNames[d])),
                  ],
                  onChanged: (v) => setState(() => _testDay = v ?? 1),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.schedule_rounded, size: 16),
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay(
                              hour: _testStart ~/ 60,
                              minute: _testStart % 60,
                            ),
                          );
                          if (picked != null) {
                            setState(
                              () => _testStart = picked.hour * 60 + picked.minute,
                            );
                          }
                        },
                        label: Text('Start: ${_fmtMinutes(_testStart)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.schedule_rounded, size: 16),
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: TimeOfDay(
                              hour: _testEnd ~/ 60,
                              minute: _testEnd % 60,
                            ),
                          );
                          if (picked != null) {
                            setState(
                              () => _testEnd = picked.hour * 60 + picked.minute,
                            );
                          }
                        },
                        label: Text('End: ${_fmtMinutes(_testEnd)}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.add_circle_outline_rounded),
                      onPressed: () {
                        if (_testEnd <= _testStart) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('End time must be after start time.'),
                            ),
                          );
                          return;
                        }
                        setState(() {
                          _sandboxAdds.add(
                            ScheduleEntryModel(
                              id: _uuid.v4(),
                              title: _titleCtrl.text.trim().isEmpty
                                  ? 'Test Block'
                                  : _titleCtrl.text.trim(),
                              dayOfWeek: _testDay,
                              startMinutes: _testStart,
                              endMinutes: _testEnd,
                              updatedAt: DateTime.now().toUtc(),
                            ),
                          );
                        });
                      },
                      label: Text(
                        'Simulate Add (${_fmtMinutes(_testStart)}–${_fmtMinutes(_testEnd)})',
                      ),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.refresh_rounded),
                      onPressed: () => setState(() => _sandboxAdds.clear()),
                      label: const Text('Reset Sandbox'),
                    ),
                    if (_sandboxAdds.isNotEmpty)
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.check_rounded),
                        onPressed: () async {
                          for (final item in _sandboxAdds) {
                            await ref
                                .read(schedulesProvider.notifier)
                                .upsert(item);
                          }
                          setState(() => _sandboxAdds.clear());
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Scenario applied to schedule.'),
                              ),
                            );
                          }
                        },
                        label: const Text('Apply to Schedule'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (_sandboxAdds.isNotEmpty) ...[
            const SizedBox(height: 12),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Simulated Blocks (${_sandboxAdds.length})',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  for (int i = 0; i < _sandboxAdds.length; i++)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${_dayNames[_sandboxAdds[i].dayOfWeek]} · ${_sandboxAdds[i].title}',
                      ),
                      subtitle: Text(
                        '${_fmtMinutes(_sandboxAdds[i].startMinutes)} – ${_fmtMinutes(_sandboxAdds[i].endMinutes)}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove block',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () =>
                            setState(() => _sandboxAdds.removeAt(i)),
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          GlassCard(
            borderColor: conflicts.isEmpty
                ? AppColors.emerald
                : AppColors.coral,
            child: Text(
              conflicts.isEmpty
                  ? 'Zero conflicts detected in this scenario (${_sandboxAdds.length} simulated blocks).'
                  : 'Conflicts detected: ${conflicts.map((c) => '${c.first.title} vs ${c.second.title}').join('; ')}',
            ),
          ),
        ],
      ),
    );
  }
}

/// #32 FocusSpace & #33 Productivity Analytics.
class FocusSpaceScreen extends ConsumerStatefulWidget {
  const FocusSpaceScreen({super.key});

  @override
  ConsumerState<FocusSpaceScreen> createState() => _FocusSpaceScreenState();
}

class _FocusSpaceScreenState extends ConsumerState<FocusSpaceScreen> {
  int _focusMinutes = 25;
  int _remainingSeconds = 25 * 60;
  bool _running = false;
  bool _isBreak = false;
  bool _ambientSoundOn = false;
  Timer? _timer;
  DateTime? _endAt;
  int _completedSessionsToday = 0;
  int _totalSessionsAll = 0;
  int _loggedMinutesTotal = 0;

  @override
  void initState() {
    super.initState();
    _loadFocusStats();
    _restoreActiveTimer();
  }

  Future<void> _persistTimerState() async {
    if (_endAt == null) return;
    await ref.read(appDatabaseProvider).putRecord(
      StorageStores.preferences,
      'focus_active_timer',
      {
        'id': 'focus_active_timer',
        'endAtMs': _endAt!.millisecondsSinceEpoch,
        'focusMinutes': _focusMinutes,
        'isBreak': _isBreak,
      },
    );
  }

  Future<void> _clearTimerState() async {
    await ref
        .read(appDatabaseProvider)
        .deleteRecord(StorageStores.preferences, 'focus_active_timer');
  }

  Future<void> _restoreActiveTimer() async {
    final rec = await ref
        .read(appDatabaseProvider)
        .getRecord(StorageStores.preferences, 'focus_active_timer');
    if (!mounted || rec == null) return;
    final endAtMs = (rec['endAtMs'] as num?)?.toInt();
    final mins = (rec['focusMinutes'] as num?)?.toInt() ?? 25;
    final isBreak = rec['isBreak'] == true;
    if (endAtMs == null) return;
    final endAt = DateTime.fromMillisecondsSinceEpoch(endAtMs);
    final left = endAt.difference(DateTime.now()).inSeconds;
    if (left <= 0) {
      await _clearTimerState();
      if (!isBreak && mins > 0) {
        await _logCompletedSession(mins);
      }
      if (mounted) {
        setState(() {
          _running = false;
          _endAt = null;
          _focusMinutes = mins;
          _isBreak = isBreak;
          _remainingSeconds = mins * 60;
        });
      }
    } else {
      setState(() {
        _focusMinutes = mins;
        _isBreak = isBreak;
        _remainingSeconds = left;
        _endAt = endAt;
        _running = true;
      });
      _startTicker();
    }
  }

  void _startTicker() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) async {
      final left = _endAt == null
          ? _remainingSeconds - 1
          : _endAt!.difference(DateTime.now()).inSeconds;
      if (left <= 0) {
        t.cancel();
        _endAt = null;
        await _clearTimerState();
        if (!_isBreak) {
          await _logCompletedSession(_focusMinutes);
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Break finished! Ready for next focus block.'),
            ),
          );
        }
        if (mounted) {
          setState(() {
            _running = false;
            _remainingSeconds = _focusMinutes * 60;
          });
        }
      } else {
        if (mounted) setState(() => _remainingSeconds = left);
      }
    });
  }

  Future<void> _loadFocusStats() async {
    final rows = await ref
        .read(appDatabaseProvider)
        .listRecords(StorageStores.focusSessions);
    final nowLocal = DateTime.now();
    int todayCount = 0;
    int total = 0;
    for (final r in rows) {
      total += (r['minutes'] as num?)?.toInt() ?? 0;
      final dt = DateTime.tryParse((r['completedAt'] as String?) ?? '')?.toLocal();
      if (dt != null &&
          dt.year == nowLocal.year &&
          dt.month == nowLocal.month &&
          dt.day == nowLocal.day) {
        todayCount++;
      }
    }
    if (mounted) {
      setState(() {
        _completedSessionsToday = todayCount;
        _totalSessionsAll = rows.length;
        _loggedMinutesTotal = total;
      });
    }
  }

  void _toggleTimer() {
    if (_running) {
      _timer?.cancel();
      _endAt = null;
      _clearTimerState();
      setState(() => _running = false);
      return;
    }
    _endAt = DateTime.now().add(Duration(seconds: _remainingSeconds));
    setState(() => _running = true);
    _persistTimerState();
    _startTicker();
  }

  Future<void> _logCompletedSession(int mins) async {
    final id = _uuid.v4();
    await ref.read(appDatabaseProvider).putRecord(
      StorageStores.focusSessions,
      id,
      {
        'id': id,
        'minutes': mins,
        'completedAt': DateTime.now().toUtc().toIso8601String(),
      },
    );
    await _loadFocusStats();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Logged $mins-minute focus session!')),
      );
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(dataEpochProvider, (_, _) => _loadFocusStats());
    final tasks = ref.watch(tasksProvider);
    final completedTasks = tasks
        .where((t) => t.status == TaskStatus.completed)
        .length;
    final mins = (_remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (_remainingSeconds % 60).toString().padLeft(2, '0');

    final progress = _focusMinutes > 0
        ? (1 - (_remainingSeconds / (_focusMinutes * 60))).clamp(0.0, 1.0)
        : 0.0;

    return Scaffold(
      appBar: AppBar(title: const Text('FocusSpace & Analytics')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'FOCUSSPACE DEEP-WORK ENGINE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.cyan,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _running
                      ? (_isBreak
                            ? 'Break Timer Running'
                            : 'Focus Session Running')
                      : 'Distraction-Free Study Timer',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Today',
                        value: '$_completedSessionsToday',
                        icon: Icons.bolt_rounded,
                        accent: AppColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Focused',
                        value: '${_loggedMinutesTotal}m',
                        icon: Icons.timer_rounded,
                        accent: AppColors.violet,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Completed',
                        value: '$completedTasks',
                        icon: Icons.task_alt_rounded,
                        accent: AppColors.emerald,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AnimatedContainer(
            duration: const Duration(milliseconds: 280),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: _ambientSoundOn
                  ? LinearGradient(
                      colors: [
                        AppColors.cyan.withValues(alpha: 0.08),
                        AppColors.violet.withValues(alpha: 0.12),
                      ],
                    )
                  : null,
            ),
            child: GlassCard(
              borderColor: _running ? AppColors.cyan : AppColors.violet,
              child: Column(
              children: [
                SizedBox(
                  width: 210,
                  height: 210,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 196,
                        height: 196,
                        child: CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 10,
                          backgroundColor: AppColors.slateMuted.withValues(
                            alpha: 0.25,
                          ),
                          color: _running ? AppColors.cyan : AppColors.violet,
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$mins:$secs',
                            style: Theme.of(context).textTheme.displayMedium
                                ?.copyWith(fontFamily: 'SpaceGrotesk'),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$_focusMinutes min ${_isBreak ? 'break' : 'block'}',
                            style: Theme.of(context).textTheme.labelMedium
                                ?.copyWith(color: AppColors.cyan),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final m in [5, 15, 25, 45, 60])
                      ChoiceChip(
                        label: Text(m == 5 ? '5m Break' : '${m}m Focus'),
                        selected: _focusMinutes == m,
                        onSelected: _running
                            ? null
                            : (_) => setState(() {
                                _focusMinutes = m;
                                _isBreak = m == 5;
                                _remainingSeconds = m * 60;
                              }),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Slider(
                  min: 5,
                  max: 90,
                  divisions: 17,
                  value: _focusMinutes.clamp(5, 90).toDouble(),
                  label: '$_focusMinutes min',
                  onChanged: _running
                      ? null
                      : (v) => setState(() {
                          _focusMinutes = v.round();
                          _isBreak = false;
                          _remainingSeconds = _focusMinutes * 60;
                        }),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: _toggleTimer,
                      icon: Icon(
                        _running
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      label: Text(_running ? 'Pause' : 'Start Focus'),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      onPressed: () {
                        _timer?.cancel();
                        _endAt = null;
                        _clearTimerState();
                        setState(() {
                          _running = false;
                          _remainingSeconds = _focusMinutes * 60;
                        });
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('Reset'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _ambientSoundOn,
                  onChanged: (v) => setState(() => _ambientSoundOn = v),
                  title: const Text('Quiet Ambient Focus Mode'),
                  subtitle: Text(
                    _ambientSoundOn
                        ? 'Visual calm tint active (zero background audio drain)'
                        : 'Silent mode',
                  ),
                ),
              ],
            ),
          ),
          ),
          const SizedBox(height: 14),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Productivity Analytics (Supportive Summary)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text('Completed tasks: $completedTasks'),
                Text('Sessions today: $_completedSessionsToday · All-time: $_totalSessionsAll'),
                Text('Total focused minutes: $_loggedMinutesTotal min'),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _logCompletedSession(_focusMinutes),
                      icon: const Icon(Icons.add_task_rounded),
                      label: const Text('Log Manual Focus Session'),
                    ),
                    if (_totalSessionsAll > 0)
                      TextButton.icon(
                        onPressed: () async {
                          final ok = await showConfirmDeleteDialog(
                            context,
                            title: 'Clear Focus History?',
                            message: 'Reset all $_totalSessionsAll logged sessions?',
                            confirmLabel: 'Clear',
                          );
                          if (ok) {
                            await ref
                                .read(appDatabaseProvider)
                                .clearStore(StorageStores.focusSessions);
                            await _loadFocusStats();
                          }
                        },
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: const Text('Clear Sessions'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
