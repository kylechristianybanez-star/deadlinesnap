import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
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

/// #23 ScheduleSnap, #24 SmartCalendar (Day/Week/Month), #25 ClassPulse,
/// #29 FreeTime Planner, and #31 SmartConflict.
class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends ConsumerState<ScheduleScreen> {
  String _view = 'week'; // day, week, month
  int _selectedDay = DateTime.now().weekday;

  Future<void> _addEntry() async {
    final titleCtrl = TextEditingController();
    final roomCtrl = TextEditingController();
    int day = _selectedDay;
    int startMin = 9 * 60;
    int endMin = 10 * 60 + 30;
    String kind = 'class';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const FuturisticDialogHeader(
            icon: Icons.calendar_month_rounded,
            title: 'Add Schedule Block',
            subtitle: 'SmartConflict & FreeTimePlanner aware',
            accent: AppColors.violetSoft,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Class / Event Title *',
                    hintText: 'e.g., CS 101 Lecture',
                    prefixIcon: Icon(Icons.class_rounded),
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
                      child: OutlinedButton(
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
                        child: Text('Start: ${_fmtMinutes(startMin)}'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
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
                        child: Text('End: ${_fmtMinutes(endMin)}'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: kind,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(value: 'class', child: Text('Class')),
                    DropdownMenuItem(value: 'exam', child: Text('Exam')),
                    DropdownMenuItem(value: 'study', child: Text('Study')),
                    DropdownMenuItem(
                      value: 'group_meeting',
                      child: Text('Group Meeting'),
                    ),
                  ],
                  onChanged: (v) => setS(() => kind = v ?? 'class'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty || endMin <= startMin) {
                  return;
                }
                Navigator.of(ctx).pop(true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && mounted) {
      await ref
          .read(schedulesProvider.notifier)
          .upsert(
            ScheduleEntryModel(
              id: _uuid.v4(),
              title: titleCtrl.text.trim(),
              dayOfWeek: day,
              startMinutes: startMin,
              endMinutes: endMin,
              room: roomCtrl.text.trim(),
              kind: kind,
              updatedAt: DateTime.now().toUtc(),
            ),
          );
    }
  }

  /// #23 ScheduleSnap — parse pasted timetable lines into editable imports.
  Future<void> _openScheduleSnapImport() async {
    final textCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('ScheduleSnap Timetable Import'),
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
                final m = regex.firstMatch(raw.trim());
                if (m == null) continue;
                final day = dayMap[m.group(1)!.toLowerCase()] ?? 1;
                final start =
                    int.parse(m.group(2)!) * 60 + int.parse(m.group(3)!);
                final end =
                    int.parse(m.group(4)!) * 60 + int.parse(m.group(5)!);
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
                }
              }
              if (ctx.mounted) {
                Navigator.of(ctx).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Imported $imported schedule block(s).'),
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

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(schedulesProvider);
    final tasks = ref.watch(tasksProvider);
    final conflicts = SmartConflictDetector.detect(entries);
    final freeSlots = FreeTimePlanner.findSlots(
      dayOfWeek: _selectedDay,
      schedule: entries,
    );

    final now = DateTime.now();
    final nowMin = now.hour * 60 + now.minute;
    final todayClasses =
        entries
            .where((e) => e.dayOfWeek == now.weekday && e.endMinutes > nowMin)
            .toList()
          ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    final nextClass = todayClasses.isNotEmpty ? todayClasses.first : null;

    final visibleEntries = _view == 'day'
        ? entries.where((e) => e.dayOfWeek == _selectedDay).toList()
        : entries;

    return Scaffold(
      appBar: AppBar(
        title: const Text('SmartCalendar & Schedule'),
        actions: [
          IconButton(
            tooltip: 'ScheduleSnap Import',
            onPressed: _openScheduleSnapImport,
            icon: const Icon(Icons.playlist_add_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addEntry,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Block'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          // #25 ClassPulse
          GlassCard(
            child: Row(
              children: [
                const Icon(Icons.bolt_rounded, color: AppColors.cyan, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: nextClass == null
                      ? const Text(
                          'ClassPulse: No more classes remaining today.',
                        )
                      : Text(
                          nextClass.startMinutes <= nowMin
                              ? 'ClassPulse: "${nextClass.title}" in progress until ${_fmtMinutes(nextClass.endMinutes)}'
                              : 'ClassPulse: "${nextClass.title}" starts in ${nextClass.startMinutes - nowMin} min (${_fmtMinutes(nextClass.startMinutes)})',
                        ),
                ),
              ],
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
              ButtonSegment(value: 'day', label: Text('Day')),
              ButtonSegment(value: 'week', label: Text('Week')),
              ButtonSegment(value: 'month', label: Text('Month')),
            ],
            selected: {_view},
            onSelectionChanged: (s) => setState(() => _view = s.first),
          ),
          const SizedBox(height: 10),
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
          if (_view == 'month')
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Monthly Deadlines & Milestones',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  if (tasks.where((t) => t.dueDate != null).isEmpty)
                    const Text('No dated deadlines this month.')
                  else
                    for (final t
                        in tasks.where((t) => t.dueDate != null).take(12))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event_note_rounded),
                        title: Text(t.title),
                        subtitle: Text(AppStrings.formatDate(t.dueDate!)),
                      ),
                ],
              ),
            )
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
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${_dayNames[e.dayOfWeek]} · ${e.title}'),
                      subtitle: Text(
                        '${_fmtMinutes(e.startMinutes)} – ${_fmtMinutes(e.endMinutes)}${e.room.isEmpty ? '' : ' · ${e.room}'}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove schedule entry',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () =>
                            ref.read(schedulesProvider.notifier).remove(e.id),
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
class CampusModeScreen extends ConsumerWidget {
  const CampusModeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final schedules = ref.watch(schedulesProvider);
    final subjects = ref.watch(subjectsProvider);
    final tasks = ref.watch(tasksProvider);

    final tomorrowClasses =
        schedules.where((s) => s.dayOfWeek == tomorrow.weekday).toList()
          ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));

    final tomorrowTasks = tasks
        .where(
          (t) =>
              t.status != TaskStatus.completed &&
              t.dueDate != null &&
              t.dueDate!.year == tomorrow.year &&
              t.dueDate!.month == tomorrow.month &&
              t.dueDate!.day == tomorrow.day,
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
                    Text(
                      '• ${_fmtMinutes(c.startMinutes)}: ${c.title} ${c.room}',
                    ),
                const SizedBox(height: 8),
                Text('Deadlines Due Tomorrow (${tomorrowTasks.length}):'),
                if (tomorrowTasks.isEmpty)
                  const Text('• No tasks due tomorrow.')
                else
                  for (final t in tomorrowTasks) Text('• ${t.title}'),
                const SizedBox(height: 8),
                Text('SmartPack Materials:'),
                for (final sub in subjects)
                  if (sub.materials.isNotEmpty)
                    Text('• ${sub.code}: ${sub.materials.join(', ')}'),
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
  final int _testStart = 10 * 60;
  final int _testEnd = 11 * 60 + 30;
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
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () {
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
                      child: const Text('Simulate Add (10:00-11:30)'),
                    ),
                    OutlinedButton(
                      onPressed: () => setState(() => _sandboxAdds.clear()),
                      child: const Text('Reset Sandbox'),
                    ),
                    if (_sandboxAdds.isNotEmpty)
                      FilledButton.tonal(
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
                        child: const Text('Apply to Schedule'),
                      ),
                  ],
                ),
              ],
            ),
          ),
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
  bool _ambientSoundOn = false;
  Timer? _timer;
  int _completedSessionsToday = 0;
  int _loggedMinutesTotal = 0;

  @override
  void initState() {
    super.initState();
    _loadFocusStats();
  }

  Future<void> _loadFocusStats() async {
    final rows = await ref
        .read(appDatabaseProvider)
        .listRecords(StorageStores.focusSessions);
    int total = 0;
    for (final r in rows) {
      total += (r['minutes'] as num?)?.toInt() ?? 0;
    }
    if (mounted) {
      setState(() {
        _completedSessionsToday = rows.length;
        _loggedMinutesTotal = total;
      });
    }
  }

  void _toggleTimer() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
      return;
    }
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) async {
      if (_remainingSeconds <= 1) {
        t.cancel();
        await _logCompletedSession(_focusMinutes);
        if (mounted) {
          setState(() {
            _running = false;
            _remainingSeconds = _focusMinutes * 60;
          });
        }
      } else {
        if (mounted) setState(() => _remainingSeconds--);
      }
    });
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
                      ? 'Focus Session Running'
                      : 'Distraction-Free Study Timer',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Sessions',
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
          GlassCard(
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
                            '$_focusMinutes min block',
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
                        ? 'Visual focus pacing active (zero background audio drain)'
                        : 'Silent mode',
                  ),
                ),
              ],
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
                Text('Focus sessions logged: $_completedSessionsToday'),
                Text('Total focused minutes: $_loggedMinutesTotal min'),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () => _logCompletedSession(_focusMinutes),
                  icon: const Icon(Icons.add_task_rounded),
                  label: const Text('Log Manual Focus Session'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
