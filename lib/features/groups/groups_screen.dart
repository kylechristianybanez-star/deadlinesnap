import 'dart:convert';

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

const _uuid = Uuid();

class GroupBundleValidation {
  const GroupBundleValidation._();

  /// #86 Strict PeerSync validation for untrusted JSON/QR payloads.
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
    return decoded;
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

  Future<void> _loadGroups() async {
    final rows = await ref
        .read(appDatabaseProvider)
        .listRecords(StorageStores.groups);
    if (mounted) setState(() => _groups = rows);
  }

  Future<void> _deleteGroup(String id) async {
    await ref.read(appDatabaseProvider).deleteRecord(StorageStores.groups, id);
    await _loadGroups();
  }

  Future<void> _deleteGroupTask(
    Map<String, dynamic> group,
    int taskIndex,
  ) async {
    final copy = Map<String, dynamic>.from(group);
    final list = List<Map<String, dynamic>>.from(
      (copy['tasks'] as List? ?? const []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );
    if (taskIndex < 0 || taskIndex >= list.length) return;
    list.removeAt(taskIndex);
    copy['tasks'] = list;
    await ref
        .read(appDatabaseProvider)
        .putRecord(StorageStores.groups, copy['id'] as String, copy);
    await _loadGroups();
  }

  Future<void> _deleteContribution(
    Map<String, dynamic> group,
    int contribIndex,
  ) async {
    final copy = Map<String, dynamic>.from(group);
    final list = List<Map<String, dynamic>>.from(
      (copy['contributions'] as List? ?? const []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );
    if (contribIndex < 0 || contribIndex >= list.length) return;
    list.removeAt(contribIndex);
    copy['contributions'] = list;
    await ref
        .read(appDatabaseProvider)
        .putRecord(StorageStores.groups, copy['id'] as String, copy);
    await _loadGroups();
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
          FilledButton(
            onPressed: () {
              if (nameCtrl.text.trim().length < 2) return;
              Navigator.of(ctx).pop(true);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final id = _uuid.v4();
      await ref.read(appDatabaseProvider).putRecord(StorageStores.groups, id, {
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
      }, searchText: nameCtrl.text.trim());
      await _loadGroups();
    }
  }

  Future<void> _importPeerSync() async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('PeerSync Import (Validated JSON)'),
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
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Validate & Join'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      try {
        final payload = GroupBundleValidation.validatePeerSyncPayload(
          ctrl.text,
        );
        final id = _uuid.v4();
        await ref.read(appDatabaseProvider).putRecord(
          StorageStores.groups,
          id,
          {
            'id': id,
            'name': payload['groupName'],
            'role': 'member',
            'inviteCode': payload['inviteCode'] ?? 'PEERSYNC',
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
          },
        );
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
        title: const Text('Add Shared Task'),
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
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Add'),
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
      await ref
          .read(appDatabaseProvider)
          .putRecord(StorageStores.groups, copy['id'] as String, copy);
      await _loadGroups();
    }
  }

  Future<void> _addContribution(Map<String, dynamic> group) async {
    final memberCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Record GroupFund Contribution'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Records only — DeadlineSnap does not hold money or verify payments.',
            ),
            const SizedBox(height: 8),
            TextField(
              controller: memberCtrl,
              decoration: const InputDecoration(labelText: 'Member Name *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount (PHP) *'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Record'),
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
        await ref
            .read(appDatabaseProvider)
            .putRecord(StorageStores.groups, copy['id'] as String, copy);
        await _loadGroups();
      }
    }
  }

  Future<void> _exportGroupPdf(Map<String, dynamic> group) async {
    final doc = pw.Document();
    final tasks = (group['tasks'] as List? ?? const []);
    final contribs = (group['contributions'] as List? ?? const []);
    doc.addPage(
      pw.Page(
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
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
          ],
        ),
      ),
    );
    final bytes = await doc.save();
    await Printing.layoutPdf(onLayout: (_) async => bytes);
  }

  @override
  Widget build(BuildContext context) {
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
                                tooltip: 'Delete group',
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: () =>
                                    _deleteGroup(g['id'] as String),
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
                                      await ref
                                          .read(appDatabaseProvider)
                                          .putRecord(
                                            StorageStores.groups,
                                            copy['id'] as String,
                                            copy,
                                          );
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
                                onPressed: () {
                                  showDialog<void>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text(
                                        'SmartInvite / PeerSync QR',
                                      ),
                                      content: SizedBox(
                                        width: 220,
                                        height: 220,
                                        child: Center(
                                          child: QrImageView(
                                            data: peerJson,
                                            size: 200,
                                            backgroundColor: Colors.white,
                                          ),
                                        ),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Share.share(peerJson),
                                          child: const Text('Share JSON'),
                                        ),
                                        FilledButton(
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(),
                                          child: const Text('Close'),
                                        ),
                                      ],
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
