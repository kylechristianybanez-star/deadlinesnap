import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../core/config/app_config.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';
import '../../data/storage/app_database.dart';
import '../../domain/models/app_models.dart';
import '../../domain/nlp/language_intelligence.dart';

const _uuid = Uuid();

class GroupBundleValidation {
  const GroupBundleValidation._();

  static String _cleanStr(dynamic val, {int maxLen = 200, String fallback = ''}) {
    final s = (val?.toString() ?? '').trim();
    if (s.isEmpty) return fallback;
    return s.length > maxLen ? s.substring(0, maxLen) : s;
  }

  /// #86 Strict PeerSync validation & sanitization for untrusted JSON/QR payloads.
  static Map<String, dynamic> validatePeerSyncPayload(String raw) {
    if (raw.length > 512 * 1024) {
      throw const FormatException('PeerSync payload exceeds 512 KB limit.');
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('PeerSync payload must be a JSON object.');
    }
    if (decoded['format'] != 'deadlinesnap-peersync-v1') {
      throw const FormatException('Unsupported PeerSync payload format.');
    }
    final name = decoded['groupName']?.toString().trim() ?? '';
    if (name.length < 2 || name.length > 100) {
      throw const FormatException('Invalid group name in PeerSync payload.');
    }
    final expiresAtStr = decoded['expiresAt']?.toString();
    if (expiresAtStr != null) {
      final exp = DateTime.tryParse(expiresAtStr);
      if (exp == null || exp.isBefore(DateTime.now().toUtc())) {
        throw const FormatException('Invite or PeerSync payload has expired.');
      }
    }

    final rawInvite = _cleanStr(decoded['inviteCode'], maxLen: 24, fallback: 'PEERSYNC');
    final safeInvite = rawInvite.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');

    final rawTasks = decoded['tasks'];
    if (rawTasks != null && rawTasks is! List) {
      throw const FormatException('Invalid tasks list in PeerSync payload.');
    }
    final safeTasks = <Map<String, dynamic>>[];
    for (final item in (rawTasks as List? ?? const []).take(500)) {
      if (item is! Map) continue;
      final title = _cleanStr(item['title'], maxLen: 200);
      if (title.isEmpty) continue;
      safeTasks.add({
        'id': _cleanStr(item['id'], maxLen: 64, fallback: _uuid.v4()),
        'title': title,
        'assignee': _cleanStr(item['assignee'], maxLen: 80, fallback: 'Member'),
        'done': item['done'] == true,
      });
    }

    final rawContribs = decoded['contributions'];
    if (rawContribs != null && rawContribs is! List) {
      throw const FormatException('Invalid contributions list in PeerSync payload.');
    }
    final safeContribs = <Map<String, dynamic>>[];
    for (final item in (rawContribs as List? ?? const []).take(500)) {
      if (item is! Map) continue;
      final member = _cleanStr(item['member'], maxLen: 80);
      final centavos = (item['centavos'] is num)
          ? (item['centavos'] as num).toInt()
          : -1;
      if (member.isEmpty || centavos <= 0) continue;
      safeContribs.add({
        'member': member,
        'centavos': centavos,
        'recordedAt': _cleanStr(
          item['recordedAt'],
          maxLen: 40,
          fallback: DateTime.now().toUtc().toIso8601String(),
        ),
      });
    }

    final rawMeetings = decoded['meetings'];
    if (rawMeetings != null && rawMeetings is! List) {
      throw const FormatException('Invalid meetings list in PeerSync payload.');
    }
    final safeMeetings = <Map<String, dynamic>>[];
    for (final item in (rawMeetings as List? ?? const []).take(200)) {
      if (item is! Map) continue;
      final topic = _cleanStr(item['topic'], maxLen: 160);
      if (topic.isEmpty) continue;
      safeMeetings.add({
        'topic': topic,
        'when': _cleanStr(item['when'], maxLen: 160, fallback: 'TBD'),
      });
    }

    final rawNotices = decoded['announcements'];
    if (rawNotices != null && rawNotices is! List) {
      throw const FormatException('Invalid announcements list in PeerSync payload.');
    }
    final safeNotices = <String>[];
    for (final item in (rawNotices as List? ?? const []).take(200)) {
      final s = _cleanStr(item, maxLen: 500);
      if (s.isNotEmpty) safeNotices.add(s);
    }

    return {
      'format': 'deadlinesnap-peersync-v1',
      'groupName': name,
      'inviteCode': safeInvite.isEmpty ? 'PEERSYNC' : safeInvite,
      'expiresAt': ?expiresAtStr,
      'tasks': safeTasks,
      'contributions': safeContribs,
      'meetings': safeMeetings,
      'announcements': safeNotices,
    };
  }
}

/// #78 GroupConnect, #79 SmartInvite, #80 Shared Tasks, #81 Group Progress,
/// #82 GroupFund (records only), #83 Contribution Tracker, #84 Group Meetings,
/// #85 Group Announcements, #86 PeerSync (QR + JSON), #87 Group Reports.
class GroupsScreen extends ConsumerStatefulWidget {
  const GroupsScreen({super.key});

  @override
  ConsumerState<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends ConsumerState<GroupsScreen> {
  List<Map<String, dynamic>> _groups = [];

  @override
  void initState() {
    super.initState();
    _loadGroups();
  }

  String _groupSearchText(Map<String, dynamic> g) {
    final tasks = (g['tasks'] as List? ?? const [])
        .whereType<Map>()
        .map((t) => '${t['title'] ?? ''}')
        .join(' ');
    final meetings = (g['meetings'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => '${m['topic'] ?? ''}')
        .join(' ');
    final notices = (g['announcements'] as List? ?? const [])
        .map((n) => '$n')
        .join(' ');
    return '${g['name'] ?? ''} ${g['inviteCode'] ?? ''} $tasks $meetings $notices';
  }

  Future<void> _saveGroup(Map<String, dynamic> group) async {
    await ref.read(appDatabaseProvider).putRecord(
          StorageStores.groups,
          group['id'] as String,
          group,
          searchText: _groupSearchText(group),
        );
  }

  Future<void> _loadGroups() async {
    final rows = await ref
        .read(appDatabaseProvider)
        .listRecords(StorageStores.groups);
    if (mounted) setState(() => _groups = rows);
  }

  Future<void> _deleteGroup(Map<String, dynamic> group) async {
    final ok = await showConfirmDeleteDialog(
      context,
      title: 'Delete Group?',
      message: 'Remove "${group['name']}" and all its tasks & records?',
    );
    if (!ok) return;
    await ref
        .read(appDatabaseProvider)
        .deleteRecord(StorageStores.groups, group['id'] as String);
    await _loadGroups();
  }

  Future<void> _editGroupName(Map<String, dynamic> group) async {
    final ctrl = TextEditingController(text: group['name'] as String? ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: const FuturisticDialogHeader(
          icon: Icons.edit_rounded,
          title: 'Rename Group',
          accent: AppColors.cyan,
        ),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(labelText: 'Group Name *'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.check_rounded),
            onPressed: () {
              if (ctrl.text.trim().length < 2) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Group name must be at least 2 characters.'),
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
    );
    if (ok == true) {
      final copy = Map<String, dynamic>.from(group);
      copy['name'] = ctrl.text.trim();
      await _saveGroup(copy);
      await _loadGroups();
    }
  }

  Future<void> _deleteGroupTask(
    Map<String, dynamic> group,
    int taskIndex,
  ) async {
    final ok = await showConfirmDeleteDialog(
      context,
      title: 'Remove Shared Task?',
      message: 'Delete this task from ${group['name']}?',
    );
    if (!ok) return;
    final copy = Map<String, dynamic>.from(group);
    final list = List<Map<String, dynamic>>.from(
      (copy['tasks'] as List? ?? const []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );
    if (taskIndex < 0 || taskIndex >= list.length) return;
    list.removeAt(taskIndex);
    copy['tasks'] = list;
    await _saveGroup(copy);
    await _loadGroups();
  }

  Future<void> _deleteContribution(
    Map<String, dynamic> group,
    int contribIndex,
  ) async {
    final ok = await showConfirmDeleteDialog(
      context,
      title: 'Remove Contribution?',
      message: 'Delete this recorded GroupFund entry?',
    );
    if (!ok) return;
    final copy = Map<String, dynamic>.from(group);
    final list = List<Map<String, dynamic>>.from(
      (copy['contributions'] as List? ?? const []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );
    if (contribIndex < 0 || contribIndex >= list.length) return;
    list.removeAt(contribIndex);
    copy['contributions'] = list;
    await _saveGroup(copy);
    await _loadGroups();
  }

  Future<void> _addMeeting(Map<String, dynamic> group) async {
    final titleCtrl = TextEditingController();
    final timeCtrl = TextEditingController(text: 'Fri 4:00 PM · Library / Zoom');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: const FuturisticDialogHeader(
          icon: Icons.video_call_rounded,
          title: 'Schedule Group Meeting',
          accent: AppColors.violet,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Agenda / Topic *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: timeCtrl,
              decoration: const InputDecoration(labelText: 'Time & Location'),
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
              if (titleCtrl.text.trim().isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Enter a meeting topic.')),
                );
                return;
              }
              Navigator.of(ctx).pop(true);
            },
            label: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final copy = Map<String, dynamic>.from(group);
      final list = List<Map<String, dynamic>>.from(
        (copy['meetings'] as List? ?? const []).map(
          (e) => Map<String, dynamic>.from(e as Map),
        ),
      );
      list.add({
        'topic': titleCtrl.text.trim(),
        'when': timeCtrl.text.trim(),
      });
      copy['meetings'] = list;
      await _saveGroup(copy);
      await _loadGroups();
    }
  }

  Future<void> _deleteMeeting(Map<String, dynamic> group, int idx) async {
    final list = List<Map<String, dynamic>>.from(
      (group['meetings'] as List? ?? const []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );
    if (idx < 0 || idx >= list.length) return;
    final ok = await showConfirmDeleteDialog(
      context,
      title: 'Delete Group Meeting?',
      message: 'Remove "${list[idx]['topic']}"?',
    );
    if (!ok) return;
    final copy = Map<String, dynamic>.from(group);
    list.removeAt(idx);
    copy['meetings'] = list;
    await _saveGroup(copy);
    await _loadGroups();
  }

  Future<void> _addMeetingToCalendar(
    Map<String, dynamic> group,
    Map<String, dynamic> meeting,
  ) async {
    final topic = (meeting['topic'] ?? 'Group Meeting').toString();
    final when = (meeting['when'] ?? '').toString();
    final parsed = LanguageIntelligence.parseAnnouncement('$topic $when');
    final initialDate = parsed.detectedDates.isNotEmpty
        ? parsed.detectedDates.first.toLocal()
        : DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Confirm Meeting Date',
    );
    if (picked == null || !mounted) return;
    final startMin = parsed.detectedTimeMinutes ?? 16 * 60;
    final dateOnly = DateTime(picked.year, picked.month, picked.day);
    await ref
        .read(schedulesProvider.notifier)
        .upsert(
          ScheduleEntryModel(
            id: _uuid.v4(),
            title: '${group['name']}: $topic',
            dayOfWeek: dateOnly.weekday,
            startMinutes: startMin,
            endMinutes: (startMin + 60).clamp(startMin + 15, 23 * 60 + 59),
            room: when,
            kind: 'group_meeting',
            specificDate: dateOnly,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added "$topic" (${AppStrings.formatDate(dateOnly)}) to SmartCalendar.',
          ),
        ),
      );
    }
  }

  Future<void> _addGroupAnnouncement(Map<String, dynamic> group) async {
    final msgCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: const FuturisticDialogHeader(
          icon: Icons.campaign_rounded,
          title: 'Post Group Announcement',
          accent: AppColors.amber,
        ),
        content: TextField(
          controller: msgCtrl,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Notice *',
            hintText: 'e.g., Slides deadline moved to Thursday night',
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
              if (msgCtrl.text.trim().isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Enter announcement text.')),
                );
                return;
              }
              Navigator.of(ctx).pop(true);
            },
            label: const Text('Post'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final copy = Map<String, dynamic>.from(group);
      final list = List<String>.from(
        (copy['announcements'] as List? ?? const []).map((e) => '$e'),
      );
      list.add(msgCtrl.text.trim());
      copy['announcements'] = list;
      await _saveGroup(copy);
      await _loadGroups();
    }
  }

  Future<void> _deleteGroupAnnouncement(Map<String, dynamic> group, int idx) async {
    final list = List<String>.from(
      (group['announcements'] as List? ?? const []).map((e) => '$e'),
    );
    if (idx < 0 || idx >= list.length) return;
    final ok = await showConfirmDeleteDialog(
      context,
      title: 'Delete Group Announcement?',
      message: 'Remove "${list[idx]}"?',
    );
    if (!ok) return;
    final copy = Map<String, dynamic>.from(group);
    list.removeAt(idx);
    copy['announcements'] = list;
    await _saveGroup(copy);
    await _loadGroups();
  }

  Future<void> _renewInvite(Map<String, dynamic> group) async {
    final copy = Map<String, dynamic>.from(group);
    copy['inviteExpiresAt'] = DateTime.now()
        .toUtc()
        .add(const Duration(days: 7))
        .toIso8601String();
    await _saveGroup(copy);
    await _loadGroups();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invite extended for 7 days.')),
      );
    }
  }

  Future<void> _createGroup() async {
    final nameCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: const FuturisticDialogHeader(
          icon: Icons.group_add_rounded,
          title: 'New Study / Project Group',
          subtitle: 'Create PeerSync QR & task space',
          accent: AppColors.cyan,
        ),
        content: FuturisticFormSection(
          label: 'Group Name *',
          accent: AppColors.cyan,
          child: TextField(
            controller: nameCtrl,
            decoration: const InputDecoration(
              hintText: 'e.g., CS 101 Capstone Team',
              prefixIcon: Icon(Icons.groups_rounded),
            ),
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
              if (nameCtrl.text.trim().length < 2) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Group name must be at least 2 characters.'),
                  ),
                );
                return;
              }
              Navigator.of(ctx).pop(true);
            },
            label: const Text('Create'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final id = _uuid.v4();
      final group = {
        'id': id,
        'name': nameCtrl.text.trim(),
        'role': 'owner',
        'inviteCode': 'DS-${id.substring(0, 6).toUpperCase()}',
        'inviteExpiresAt': DateTime.now()
            .toUtc()
            .add(const Duration(days: 7))
            .toIso8601String(),
        'tasks': <Map<String, dynamic>>[],
        'contributions': <Map<String, dynamic>>[],
        'meetings': <Map<String, dynamic>>[],
        'announcements': <String>[],
      };
      await _saveGroup(group);
      await _loadGroups();
    }
  }

  Future<void> _importPeerSync() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: const FuturisticDialogHeader(
          icon: Icons.qr_code_scanner_rounded,
          title: 'PeerSync Import (Validated JSON)',
          accent: AppColors.cyan,
        ),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: 'Paste PeerSync JSON bundle...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.check_rounded),
            onPressed: () => Navigator.of(ctx).pop(true),
            label: const Text('Validate & Join'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      try {
        final payload = GroupBundleValidation.validatePeerSyncPayload(
          ctrl.text,
        );
        final inviteCode = (payload['inviteCode'] as String?) ?? 'PEERSYNC';
        final existing = inviteCode != 'PEERSYNC'
            ? _groups
                  .where((g) => g['inviteCode'] == inviteCode)
                  .firstOrNull
            : null;
        if (existing != null) {
          final merged = Map<String, dynamic>.from(existing);
          merged['name'] = payload['groupName'];
          if (payload['expiresAt'] != null) {
            merged['inviteExpiresAt'] = payload['expiresAt'];
          }

          final curTasks = List<Map<String, dynamic>>.from(
            (merged['tasks'] as List? ?? const []).map(
              (e) => Map<String, dynamic>.from(e as Map),
            ),
          );
          final seenTaskKeys = {
            for (final t in curTasks)
              '${(t['title'] ?? '').toString().trim().toLowerCase()}|${t['assignee'] ?? ''}',
          };
          for (final t in (payload['tasks'] as List? ?? const [])) {
            final m = Map<String, dynamic>.from(t as Map);
            final key =
                '${(m['title'] ?? '').toString().trim().toLowerCase()}|${m['assignee'] ?? ''}';
            if (seenTaskKeys.add(key)) curTasks.add(m);
          }
          merged['tasks'] = curTasks;

          final curContribs = List<Map<String, dynamic>>.from(
            (merged['contributions'] as List? ?? const []).map(
              (e) => Map<String, dynamic>.from(e as Map),
            ),
          );
          final seenContribKeys = {
            for (final c in curContribs)
              '${c['member']}|${c['centavos']}|${c['recordedAt']}',
          };
          for (final c in (payload['contributions'] as List? ?? const [])) {
            final m = Map<String, dynamic>.from(c as Map);
            final key = '${m['member']}|${m['centavos']}|${m['recordedAt']}';
            if (seenContribKeys.add(key)) curContribs.add(m);
          }
          merged['contributions'] = curContribs;

          final curMeetings = List<Map<String, dynamic>>.from(
            (merged['meetings'] as List? ?? const []).map(
              (e) => Map<String, dynamic>.from(e as Map),
            ),
          );
          final seenMeetingKeys = {
            for (final m in curMeetings) '${m['topic']}|${m['when']}',
          };
          for (final m in (payload['meetings'] as List? ?? const [])) {
            final map = Map<String, dynamic>.from(m as Map);
            final key = '${map['topic']}|${map['when']}';
            if (seenMeetingKeys.add(key)) curMeetings.add(map);
          }
          merged['meetings'] = curMeetings;

          final curNotices = List<String>.from(
            (merged['announcements'] as List? ?? const []).map((e) => '$e'),
          );
          for (final n in (payload['announcements'] as List? ?? const [])) {
            final s = '$n';
            if (!curNotices.contains(s)) curNotices.add(s);
          }
          merged['announcements'] = curNotices;

          await _saveGroup(merged);
          await _loadGroups();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Merged PeerSync updates into "${merged['name']}"!'),
              ),
            );
          }
          return;
        }

        final id = _uuid.v4();
        final newGroup = {
          'id': id,
          'name': payload['groupName'],
          'role': 'member',
          'inviteCode': inviteCode,
          'inviteExpiresAt':
              payload['expiresAt'] ??
              DateTime.now()
                  .toUtc()
                  .add(const Duration(days: 7))
                  .toIso8601String(),
          'tasks': payload['tasks'] ?? <dynamic>[],
          'contributions': payload['contributions'] ?? <dynamic>[],
          'meetings': payload['meetings'] ?? <dynamic>[],
          'announcements': payload['announcements'] ?? <dynamic>[],
        };
        await _saveGroup(newGroup);
        await _loadGroups();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Imported PeerSync group bundle!')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Rejected untrusted input: $e')),
          );
        }
      }
    }
  }

  Future<void> _addGroupTask(Map<String, dynamic> group) async {
    final titleCtrl = TextEditingController();
    final assigneeCtrl = TextEditingController(text: 'Member');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: const FuturisticDialogHeader(
          icon: Icons.add_task_rounded,
          title: 'Add Shared Task',
          accent: AppColors.cyan,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Task Title *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: assigneeCtrl,
              decoration: const InputDecoration(labelText: 'Assignee'),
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
              if (titleCtrl.text.trim().isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Enter a task title.')),
                );
                return;
              }
              Navigator.of(ctx).pop(true);
            },
            label: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      final copy = Map<String, dynamic>.from(group);
      final list = List<Map<String, dynamic>>.from(
        (copy['tasks'] as List? ?? const []).map(
          (e) => Map<String, dynamic>.from(e as Map),
        ),
      );
      list.add({
        'id': _uuid.v4(),
        'title': titleCtrl.text.trim(),
        'assignee': assigneeCtrl.text.trim(),
        'done': false,
      });
      copy['tasks'] = list;
      await _saveGroup(copy);
      await _loadGroups();
    }
  }

  Future<void> _addContribution(Map<String, dynamic> group) async {
    final memberCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: const FuturisticDialogHeader(
          icon: Icons.payments_outlined,
          title: 'Record GroupFund Contribution',
          subtitle: 'Personal record only — no money held',
          accent: AppColors.emerald,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: memberCtrl,
              decoration: const InputDecoration(labelText: 'Member Name *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: amtCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Amount (PHP) *'),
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
              final m = Money.tryParse(amtCtrl.text);
              if (memberCtrl.text.trim().isEmpty || m == null || m.centavos <= 0) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Enter member name and positive PHP amount.'),
                  ),
                );
                return;
              }
              Navigator.of(ctx).pop(true);
            },
            label: const Text('Record'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final money = Money.tryParse(amtCtrl.text);
      if (money != null &&
          money.centavos > 0 &&
          memberCtrl.text.trim().isNotEmpty) {
        final copy = Map<String, dynamic>.from(group);
        final list = List<Map<String, dynamic>>.from(
          (copy['contributions'] as List? ?? const []).map(
            (e) => Map<String, dynamic>.from(e as Map),
          ),
        );
        list.add({
          'member': memberCtrl.text.trim(),
          'centavos': money.centavos,
          'recordedAt': DateTime.now().toIso8601String(),
        });
        copy['contributions'] = list;
        await _saveGroup(copy);
        await _loadGroups();
      }
    }
  }

  Future<void> _exportGroupPdf(Map<String, dynamic> group) async {
    final doc = pw.Document();
    final tasks = (group['tasks'] as List? ?? const []);
    final contribs = (group['contributions'] as List? ?? const []);
    final meetings = (group['meetings'] as List? ?? const []);
    final notices = (group['announcements'] as List? ?? const []);
    doc.addPage(
      pw.MultiPage(
        build: (_) => [
          pw.Text(
            'DeadlineSnap Group Report: ${group['name']}',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 10),
          pw.Text('Tasks (${tasks.length}):'),
          for (final t in tasks)
            pw.Text(
              '- ${(t as Map)['title']} [${t['assignee']}] (${t['done'] == true ? 'Done' : 'Open'})',
            ),
          pw.SizedBox(height: 10),
          pw.Text('GroupFund Recorded Contributions (${contribs.length}):'),
          for (final c in contribs)
            pw.Text(
              '- ${(c as Map)['member']}: PHP ${((c['centavos'] as num) / 100).toStringAsFixed(2)}',
            ),
          if (meetings.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Text('Meetings (${meetings.length}):'),
            for (final m in meetings)
              pw.Text('- ${(m as Map)['topic']} (${m['when']})'),
          ],
          if (notices.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            pw.Text('Announcements (${notices.length}):'),
            for (final n in notices) pw.Text('- $n'),
          ],
        ],
      ),
    );
    final bytes = await doc.save();
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(dataEpochProvider, (_, _) => _loadGroups());
    final totalTasksAll = _groups.fold<int>(
      0,
      (s, g) => s + ((g['tasks'] as List? ?? const []).length),
    );
    final totalContribsCentavos = _groups.fold<int>(0, (s, g) {
      final list = (g['contributions'] as List? ?? const []);
      return s +
          list.fold<int>(
            0,
            (cs, c) => cs + ((c as Map)['centavos'] as num).toInt(),
          );
    });

    return Scaffold(
      appBar: AppBar(
        title: const Text('Groups & PeerSync'),
        actions: [
          IconButton(
            tooltip: 'Import PeerSync JSON',
            onPressed: _importPeerSync,
            icon: const Icon(Icons.qr_code_scanner_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _createGroup,
        icon: const Icon(Icons.group_add_rounded),
        label: const Text('New Group'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GROUPCONNECT & PEERSYNC',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.cyan,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${_groups.length} Active Group(s)',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Groups',
                        value: '${_groups.length}',
                        icon: Icons.groups_rounded,
                        accent: AppColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Tasks',
                        value: '$totalTasksAll',
                        icon: Icons.checklist_rounded,
                        accent: AppColors.violet,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'GroupFund',
                        value: AppStrings.formatPhpFromCentavos(
                          totalContribsCentavos,
                        ),
                        icon: Icons.payments_rounded,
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
            child: Text(
              AppConfig.isCloudConfigured
                  ? 'Groups sync via Supabase RLS when signed in, or locally via PeerSync QR/JSON offline.'
                  : 'Offline PeerSync Active: Share compact QR invites or validated JSON files without cloud credentials.',
            ),
          ),
          const SizedBox(height: 12),
          if (_groups.isEmpty)
            const GlassCard(
              child: Text('No groups yet. Tap "New Group" to start.'),
            )
          else
            for (final g in _groups) ...[
              Builder(
                builder: (context) {
                  final tasks = (g['tasks'] as List? ?? const []);
                  final doneCount = tasks
                      .where((t) => (t as Map)['done'] == true)
                      .length;
                  final contribs = (g['contributions'] as List? ?? const []);
                  final meetings = (g['meetings'] as List? ?? const []);
                  final notices = (g['announcements'] as List? ?? const []);
                  final totalContrib = contribs.fold<int>(
                    0,
                    (s, c) => s + ((c as Map)['centavos'] as num).toInt(),
                  );
                  final peerJson = jsonEncode({
                    'format': 'deadlinesnap-peersync-v1',
                    'groupName': g['name'],
                    'inviteCode': g['inviteCode'],
                    'expiresAt': g['inviteExpiresAt'],
                    'tasks': tasks,
                    'contributions': contribs,
                    'meetings': meetings,
                    'announcements': notices,
                  });

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.groups_rounded,
                                color: AppColors.cyan,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  g['name'] as String,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ),
                              Chip(
                                label: Text(
                                  '${g['role']} · ${g['inviteCode']}',
                                ),
                              ),
                              IconButton(
                                tooltip: 'Rename group',
                                icon: const Icon(Icons.edit_rounded, size: 18),
                                onPressed: () => _editGroupName(g),
                              ),
                              IconButton(
                                tooltip: 'Delete group',
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () => _deleteGroup(g),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Progress: $doneCount/${tasks.length} tasks · Recorded GroupFund: ${AppStrings.formatPhpFromCentavos(totalContrib)}',
                          ),
                          const SizedBox(height: 8),
                          for (int ti = 0; ti < tasks.length; ti++)
                            Row(
                              children: [
                                Expanded(
                                  child: CheckboxListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    value: (tasks[ti] as Map)['done'] == true,
                                    title: Text(
                                      '${tasks[ti]['title']} (${tasks[ti]['assignee']})',
                                    ),
                                    onChanged: (val) async {
                                      final copy = Map<String, dynamic>.from(g);
                                      final nextTasks = tasks
                                          .map(
                                            (e) => Map<String, dynamic>.from(
                                              e as Map,
                                            ),
                                          )
                                          .toList();
                                      nextTasks[ti]['done'] = val ?? false;
                                      copy['tasks'] = nextTasks;
                                      await _saveGroup(copy);
                                      await _loadGroups();
                                    },
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Remove group task',
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                  ),
                                  onPressed: () => _deleteGroupTask(g, ti),
                                ),
                              ],
                            ),
                          if (contribs.isNotEmpty) ...[
                            const Divider(height: 16),
                            Text(
                              'Contributions (${contribs.length})',
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (int ci = 0; ci < contribs.length; ci++)
                                  InputChip(
                                    avatar: const Icon(
                                      Icons.payments_outlined,
                                      size: 16,
                                    ),
                                    label: Text(
                                      '${(contribs[ci] as Map)['member']}: ${AppStrings.formatPhpFromCentavos(((contribs[ci] as Map)['centavos'] as num).toInt())}',
                                    ),
                                    onDeleted: () =>
                                        _deleteContribution(g, ci),
                                  ),
                              ],
                            ),
                          ],
                          if (meetings.isNotEmpty) ...[
                            const Divider(height: 16),
                            Text(
                              'Meetings (${meetings.length})',
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                            const SizedBox(height: 6),
                            for (int mi = 0; mi < meetings.length; mi++)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.video_call_rounded,
                                      size: 16,
                                      color: AppColors.violetSoft,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        '${(meetings[mi] as Map)['topic']} (${meetings[mi]['when']})',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Add to SmartCalendar',
                                      icon: const Icon(
                                        Icons.calendar_month_rounded,
                                        size: 18,
                                        color: AppColors.cyan,
                                      ),
                                      onPressed: () => _addMeetingToCalendar(
                                        g,
                                        Map<String, dynamic>.from(
                                          meetings[mi] as Map,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Remove meeting',
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                      ),
                                      onPressed: () => _deleteMeeting(g, mi),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          if (notices.isNotEmpty) ...[
                            const Divider(height: 16),
                            Text(
                              'Announcements (${notices.length})',
                              style: Theme.of(context).textTheme.labelMedium,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (int ni = 0; ni < notices.length; ni++)
                                  InputChip(
                                    avatar: const Icon(
                                      Icons.campaign_rounded,
                                      size: 16,
                                    ),
                                    label: Text('${notices[ni]}'),
                                    onDeleted: () =>
                                        _deleteGroupAnnouncement(g, ni),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => _addGroupTask(g),
                                icon: const Icon(Icons.add_task_rounded),
                                label: const Text('Task'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _addContribution(g),
                                icon: const Icon(Icons.payments_outlined),
                                label: const Text('Contribution'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _addMeeting(g),
                                icon: const Icon(Icons.video_call_rounded),
                                label: const Text('Meeting'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _addGroupAnnouncement(g),
                                icon: const Icon(Icons.campaign_rounded),
                                label: const Text('Notice'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () {
                                  var activePeerJson = peerJson;
                                  var expiresAtStr =
                                      (g['inviteExpiresAt'] as String?) ?? '';
                                  showDialog<void>(
                                    context: context,
                                    builder: (ctx) => StatefulBuilder(
                                      builder: (ctx, setDlg) {
                                        final expDt = DateTime.tryParse(
                                          expiresAtStr,
                                        );
                                        final tooBig =
                                            activePeerJson.length > 2000;
                                        return AlertDialog(
                                          titlePadding:
                                              const EdgeInsets.fromLTRB(
                                                20,
                                                20,
                                                20,
                                                0,
                                              ),
                                          title: FuturisticDialogHeader(
                                            icon: Icons.qr_code_2_rounded,
                                            title: 'SmartInvite / PeerSync QR',
                                            subtitle:
                                                'Code: ${g['inviteCode']}${expDt != null ? ' · Exp: ${AppStrings.formatDate(expDt)}' : ''}',
                                            accent: AppColors.cyan,
                                          ),
                                          content: tooBig
                                              ? Column(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    const Icon(
                                                      Icons
                                                          .qr_code_2_rounded,
                                                      size: 48,
                                                      color: AppColors.amber,
                                                    ),
                                                    const SizedBox(height: 8),
                                                    Text(
                                                      'Bundle (${activePeerJson.length} chars) exceeds compact QR limit (2,000 chars). Share or copy JSON below.',
                                                      textAlign:
                                                          TextAlign.center,
                                                      style: Theme.of(
                                                        context,
                                                      ).textTheme.bodySmall,
                                                    ),
                                                  ],
                                                )
                                              : SizedBox(
                                                  width: 220,
                                                  height: 220,
                                                  child: Center(
                                                    child: QrImageView(
                                                      data: activePeerJson,
                                                      size: 200,
                                                      backgroundColor:
                                                          Colors.white,
                                                    ),
                                                  ),
                                                ),
                                          actions: [
                                            TextButton.icon(
                                              icon: const Icon(
                                                Icons.autorenew_rounded,
                                              ),
                                              onPressed: () async {
                                                await _renewInvite(g);
                                                final nextExp = DateTime.now()
                                                    .toUtc()
                                                    .add(
                                                      const Duration(days: 7),
                                                    )
                                                    .toIso8601String();
                                                setDlg(() {
                                                  expiresAtStr = nextExp;
                                                  activePeerJson = jsonEncode({
                                                    'format':
                                                        'deadlinesnap-peersync-v1',
                                                    'groupName': g['name'],
                                                    'inviteCode':
                                                        g['inviteCode'],
                                                    'expiresAt': nextExp,
                                                    'tasks': tasks,
                                                    'contributions': contribs,
                                                    'meetings': meetings,
                                                    'announcements': notices,
                                                  });
                                                });
                                              },
                                              label: const Text(
                                                'Renew 7-Day Invite',
                                              ),
                                            ),
                                            TextButton.icon(
                                              icon: const Icon(
                                                Icons.copy_rounded,
                                              ),
                                              onPressed: () {
                                                Clipboard.setData(
                                                  ClipboardData(
                                                    text: tooBig
                                                        ? activePeerJson
                                                        : '${g['inviteCode']}',
                                                  ),
                                                );
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      tooBig
                                                          ? 'PeerSync JSON copied.'
                                                          : 'Invite code copied.',
                                                    ),
                                                  ),
                                                );
                                              },
                                              label: Text(
                                                tooBig
                                                    ? 'Copy JSON'
                                                    : 'Copy Code',
                                              ),
                                            ),
                                            TextButton(
                                              onPressed: () => Share.share(
                                                activePeerJson,
                                              ),
                                              child: const Text('Share JSON'),
                                            ),
                                            FilledButton(
                                              onPressed: () =>
                                                  Navigator.of(ctx).pop(),
                                              child: const Text('Close'),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.qr_code_2_rounded),
                                label: const Text('QR Invite / PeerSync'),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _exportGroupPdf(g),
                                icon: const Icon(Icons.picture_as_pdf_rounded),
                                label: const Text('Export Report'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
        ],
      ),
    );
  }
}
