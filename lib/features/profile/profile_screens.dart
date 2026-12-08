import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';
import '../../data/storage/app_database.dart';
import '../../domain/models/app_models.dart';
import '../../services/ai/ai_providers.dart';
import '../../services/ai/local_model_manager.dart';
import '../../services/sync/sync_and_backup_service.dart';

/// #123 Language Settings, #130 App Settings, Hybrid AI Mode & Zero-Cost Controls.
class SettingsAndAiScreen extends ConsumerWidget {
  const SettingsAndAiScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);
    final router = ref.watch(aiRouterProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Hybrid Multi-AI')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Language',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'en', label: Text('English')),
                    ButtonSegment(value: 'fil', label: Text('Filipino')),
                  ],
                  selected: {prefs.languageCode},
                  onSelectionChanged: (s) => ref
                      .read(preferencesProvider.notifier)
                      .update(prefs.copyWith(languageCode: s.first)),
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
                  'Hybrid Multi-AI Mode (Zero-Cost: ${AppConfig.zeroCostMode ? "ON" : "Custom"})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<AiOperationMode>(
                  initialValue: prefs.aiMode,
                  items: const [
                    DropdownMenuItem(
                      value: AiOperationMode.smartHybrid,
                      child: Text(
                        'Smart Hybrid (Consented Free Cloud -> Local Fallback)',
                      ),
                    ),
                    DropdownMenuItem(
                      value: AiOperationMode.offlineOnly,
                      child: Text(
                        'Offline Only (Local Extractive / Local Model)',
                      ),
                    ),
                    DropdownMenuItem(
                      value: AiOperationMode.onlinePreferred,
                      child: Text(
                        'Online Preferred (Fail-Closed Policy Check)',
                      ),
                    ),
                  ],
                  onChanged: (m) {
                    if (m != null) {
                      ref
                          .read(preferencesProvider.notifier)
                          .update(prefs.copyWith(aiMode: m));
                    }
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: prefs.aiCloudConsent,
                  onChanged: (v) => ref
                      .read(preferencesProvider.notifier)
                      .update(prefs.copyWith(aiCloudConsent: v)),
                  title: const Text('Allow Free Cloud AI Gateway'),
                  subtitle: Text(
                    AppConfig.isAiGatewayConfigured
                        ? 'Sends PII-redacted study notes to your selected free-tier provider via gateway.'
                        : 'Gateway URL not configured in this build yet (stays offline).',
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final option in const [
                      ('gemini', 'Gemini Free'),
                      ('groq', 'Groq Free'),
                      ('openrouter', 'OpenRouter Free'),
                      ('huggingface', 'Hugging Face'),
                      ('mistral', 'Mistral Free'),
                    ])
                      ChoiceChip(
                        label: Text(option.$2),
                        selected:
                            (AiProviderRegistry.gatewayCloudIds.contains(
                                  prefs.preferredCloudAiProvider,
                                )
                                ? prefs.preferredCloudAiProvider
                                : 'gemini') ==
                            option.$1,
                        onSelected: (_) => ref
                            .read(preferencesProvider.notifier)
                            .update(
                              prefs.copyWith(
                                preferredCloudAiProvider: option.$1,
                              ),
                            ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Daily cloud calls used this session: ${router.userDailyUsed}/${router.userDailyLimit}',
                  style: Theme.of(context).textTheme.bodySmall,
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
                  'AI Providers & Gateway Status',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final p in AiProviderRegistry.catalog)
                  Builder(
                    builder: (context) {
                      final isGatewaySupported =
                          AppConfig.isAiGatewayConfigured &&
                          AiProviderRegistry.gatewayCloudIds.contains(p.id);
                      final cloudOn =
                          prefs.aiCloudConsent &&
                          prefs.aiMode != AiOperationMode.offlineOnly;
                      final selectedProvider =
                          AiProviderRegistry.gatewayCloudIds.contains(
                            prefs.preferredCloudAiProvider,
                          )
                          ? prefs.preferredCloudAiProvider
                          : 'gemini';

                      final String badgeText;
                      final bool highlightActive;
                      if (!p.isCloud) {
                        badgeText = p.id == 'local_deterministic'
                            ? 'Active'
                            : 'Optional';
                        highlightActive = p.id == 'local_deterministic';
                      } else if (!p.isZeroCostEligible) {
                        badgeText = 'Blocked';
                        highlightActive = false;
                      } else if (isGatewaySupported) {
                        if (!cloudOn) {
                          badgeText = 'Off';
                          highlightActive = false;
                        } else if (selectedProvider == p.id) {
                          badgeText = 'Active';
                          highlightActive = true;
                        } else {
                          badgeText = 'Standby';
                          highlightActive = false;
                        }
                      } else {
                        badgeText = AppConfig.isAiGatewayConfigured
                            ? 'Disabled'
                            : 'Unconfigured';
                        highlightActive = false;
                      }

                      final subtitleText = isGatewaySupported
                          ? '${p.modelId} · Verified free tier via Cloudflare gateway (tap to activate)'
                          : '${p.modelId} · ${p.termsNote}';

                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        onTap: isGatewaySupported
                            ? () => ref
                                  .read(preferencesProvider.notifier)
                                  .update(
                                    prefs.copyWith(
                                      aiCloudConsent: true,
                                      aiMode:
                                          prefs.aiMode ==
                                              AiOperationMode.offlineOnly
                                          ? AiOperationMode.smartHybrid
                                          : prefs.aiMode,
                                      preferredCloudAiProvider: p.id,
                                    ),
                                  )
                            : null,
                        title: Text(p.displayName),
                        subtitle: Text(subtitleText),
                        trailing: Chip(
                          backgroundColor: highlightActive
                              ? AppColors.emerald.withValues(alpha: 0.18)
                              : null,
                          side: highlightActive
                              ? const BorderSide(color: AppColors.emerald)
                              : null,
                          label: Text(badgeText),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              shape: const Border(),
              collapsedShape: const Border(),
              leading: const Icon(
                Icons.memory_rounded,
                color: AppColors.cyan,
              ),
              title: Text(
                'Optional Desktop Local Models (Not Required)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              subtitle: const Text(
                'Built-in Offline + 5 Free Cloud AI providers already run with zero downloads.',
              ),
              children: [
                for (final m in LocalModelManager.catalog)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(m.displayName),
                    subtitle: Text(
                      '${m.license} · ${m.downloadSizeMb} MB · Min RAM ${m.minRamMb} MB',
                    ),
                    trailing: const Chip(label: Text('Optional (Desktop)')),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #116 Theme Manager, #117 Dashboard Customization, #119 Haptics, #120 Performance Mode.
class AppearanceScreen extends ConsumerWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = ref.watch(preferencesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Appearance & Dashboard')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Theme Mode',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'dark', label: Text('Dark')),
                    ButtonSegment(value: 'light', label: Text('Light')),
                    ButtonSegment(value: 'system', label: Text('System')),
                  ],
                  selected: {prefs.themeModeName},
                  onSelectionChanged: (s) => ref
                      .read(preferencesProvider.notifier)
                      .update(prefs.copyWith(themeModeName: s.first)),
                ),
                const SizedBox(height: 10),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: prefs.performanceMode,
                  onChanged: (v) => ref
                      .read(preferencesProvider.notifier)
                      .update(prefs.copyWith(performanceMode: v)),
                  title: const Text('Performance Mode'),
                  subtitle: const Text(
                    'Reduces animations & heavy visual effects',
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: prefs.hapticsEnabled,
                  onChanged: (v) => ref
                      .read(preferencesProvider.notifier)
                      .update(prefs.copyWith(hapticsEnabled: v)),
                  title: const Text('Haptic Feedback'),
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
                  'Dashboard Card Order & Visibility',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                for (int i = 0; i < prefs.dashboardCardOrder.length; i++)
                  Builder(
                    builder: (context) {
                      final cardId = prefs.dashboardCardOrder[i];
                      final label = switch (cardId) {
                        'academic_summary' => 'Academic Summary',
                        'upcoming_deadlines' => 'Upcoming Deadlines',
                        'finance_summary' => 'Finance Summary',
                        'class_pulse' => 'ClassPulse & Schedule',
                        'savings_progress' => 'Savings Progress',
                        _ => cardId.replaceAll('_', ' '),
                      };
                      final visible =
                          !prefs.hiddenDashboardCards.contains(cardId);
                      return Row(
                        children: [
                          IconButton(
                            tooltip: 'Move up',
                            icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                            onPressed: i == 0
                                ? null
                                : () {
                                    final order = [...prefs.dashboardCardOrder];
                                    final item = order.removeAt(i);
                                    order.insert(i - 1, item);
                                    ref
                                        .read(preferencesProvider.notifier)
                                        .update(
                                          prefs.copyWith(
                                            dashboardCardOrder: order,
                                          ),
                                        );
                                  },
                          ),
                          IconButton(
                            tooltip: 'Move down',
                            icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                            onPressed: i == prefs.dashboardCardOrder.length - 1
                                ? null
                                : () {
                                    final order = [...prefs.dashboardCardOrder];
                                    final item = order.removeAt(i);
                                    order.insert(i + 1, item);
                                    ref
                                        .read(preferencesProvider.notifier)
                                        .update(
                                          prefs.copyWith(
                                            dashboardCardOrder: order,
                                          ),
                                        );
                                  },
                          ),
                          Expanded(
                            child: SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              value: visible,
                              onChanged: (on) {
                                final hidden = [...prefs.hiddenDashboardCards];
                                if (on) {
                                  hidden.remove(cardId);
                                } else if (!hidden.contains(cardId)) {
                                  hidden.add(cardId);
                                }
                                ref
                                    .read(preferencesProvider.notifier)
                                    .update(
                                      prefs.copyWith(
                                        hiddenDashboardCards: hidden,
                                      ),
                                    );
                              },
                              title: Text(label),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #18 SmartReminder & #124 Notification Settings (Quiet hours, snooze, log).
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  List<Map<String, dynamic>> _logs = [];

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  Future<void> _loadLogs() async {
    final rows = await ref
        .read(appDatabaseProvider)
        .listRecords(StorageStores.notificationLogs);
    if (mounted) setState(() => _logs = rows);
  }

  Future<void> _logTestReminder() async {
    final now = DateTime.now().toUtc();
    final id = 'log_${now.microsecondsSinceEpoch}';
    await ref.read(appDatabaseProvider).putRecord(
      StorageStores.notificationLogs,
      id,
      {
        'id': id,
        'title':
            'Reminder check · Quiet hours ${ref.read(preferencesProvider).quietHoursStart}:00–${ref.read(preferencesProvider).quietHoursEnd}:00',
        'loggedAt': now.toIso8601String(),
      },
    );
    await _loadLogs();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(dataEpochProvider, (_, _) => _loadLogs());
    final prefs = ref.watch(preferencesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Reminders & Quiet Hours')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: prefs.notificationsEnabled,
                  onChanged: (v) => ref
                      .read(preferencesProvider.notifier)
                      .update(prefs.copyWith(notificationsEnabled: v)),
                  title: const Text('Enable Reminders'),
                  subtitle: const Text(
                    'Android supports local scheduled reminders; web/PWA shows in-app notices while open (never closed-browser offline alarms).',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: prefs.quietHoursStart,
                        decoration: const InputDecoration(
                          labelText: 'Quiet Start',
                        ),
                        items: [
                          for (int h = 0; h < 24; h++)
                            DropdownMenuItem(
                              value: h,
                              child: Text('${h.toString().padLeft(2, '0')}:00'),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            ref
                                .read(preferencesProvider.notifier)
                                .update(prefs.copyWith(quietHoursStart: v));
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: prefs.quietHoursEnd,
                        decoration: const InputDecoration(
                          labelText: 'Quiet End',
                        ),
                        items: [
                          for (int h = 0; h < 24; h++)
                            DropdownMenuItem(
                              value: h,
                              child: Text('${h.toString().padLeft(2, '0')}:00'),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            ref
                                .read(preferencesProvider.notifier)
                                .update(prefs.copyWith(quietHoursEnd: v));
                          }
                        },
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
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Reminder History (${_logs.length})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _logTestReminder,
                      icon: const Icon(
                        Icons.notifications_active_rounded,
                        size: 16,
                      ),
                      label: const Text('Log Check'),
                    ),
                  ],
                ),
                if (_logs.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('No notifications logged yet.'),
                  )
                else
                  for (final l in _logs)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(l['title']?.toString() ?? 'Reminder'),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #103 Local Backup (Validated + Optional AES Encryption + Restore Preview) & #100 CloudVault.
class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  final _passCtrl = TextEditingController();
  BackupPreview? _preview;
  String _status = '';

  Future<void> _exportBackup() async {
    final svc = ref.read(syncServiceProvider);
    final json = await svc.exportBackupJson(passphrase: _passCtrl.text);
    await Share.share(json, subject: 'DeadlineSnap Backup');
    if (mounted) {
      setState(
        () => _status = _passCtrl.text.trim().isNotEmpty
            ? 'Exported AES-encrypted backup (${json.length} chars).'
            : 'Exported SHA-256 verified JSON backup (${json.length} chars).',
      );
    }
  }

  Future<void> _pickAndPreview() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json', 'txt'],
      withData: true,
    );
    if (picked == null || picked.files.single.bytes == null) return;
    try {
      final raw = utf8.decode(picked.files.single.bytes!);
      final preview = SyncAndBackupService.parseAndValidateBackup(
        raw,
        passphrase: _passCtrl.text,
      );
      if (mounted) {
        setState(() {
          _preview = preview;
          _status = 'Validated backup schema v${preview.schemaVersion}.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _preview = null;
          _status = 'Backup validation rejected: $e';
        });
      }
    }
  }

  Future<void> _copyBackupJson() async {
    final json = await ref
        .read(syncServiceProvider)
        .exportBackupJson(passphrase: _passCtrl.text);
    await Clipboard.setData(ClipboardData(text: json));
    if (mounted) {
      setState(
        () => _status = 'Backup copied to clipboard (${json.length} chars).',
      );
    }
  }

  Future<void> _applyRestore() async {
    final p = _preview;
    if (p == null) return;
    final confirm = await showConfirmDeleteDialog(
      context,
      title: 'Apply Backup Restore?',
      message:
          'This replaces current local records with the backup from ${p.exportedAt}.',
      confirmLabel: 'Restore Now',
      accent: AppColors.amber,
    );
    if (!confirm || !mounted) return;
    await ref.read(syncServiceProvider).applyValidatedBackup(p);
    await Future.wait([
      ref.read(preferencesProvider.notifier).load(),
      ref.read(tasksProvider.notifier).load(),
      ref.read(taskHistoryProvider.notifier).load(),
      ref.read(subjectsProvider.notifier).load(),
      ref.read(semestersProvider.notifier).load(),
      ref.read(schedulesProvider.notifier).load(),
      ref.read(announcementsProvider.notifier).load(),
      ref.read(transactionsProvider.notifier).load(),
      ref.read(savingsGoalsProvider.notifier).load(),
      ref.read(quickNotesProvider.notifier).load(),
      ref.read(flashcardsProvider.notifier).load(),
      ref.read(gradesProvider.notifier).load(),
      ref.read(budgetProvider.notifier).load(),
    ]);
    ref.read(dataEpochProvider.notifier).state++;
    ref.read(pinStateProvider.notifier).state++;
    if (mounted) {
      setState(() {
        _preview = null;
        _status = 'Restored backup successfully across all modules!';
      });
    }
  }

  @override
  void dispose() {
    _passCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    return Scaffold(
      appBar: AppBar(title: const Text('Local Backup & CloudVault')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _passCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Optional Encryption Passphrase',
                    hintText: 'Leave blank for plain verified JSON, or enter passphrase for AES',
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _exportBackup,
                      icon: const Icon(Icons.download_rounded),
                      label: const Text('Export Backup'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _copyBackupJson,
                      icon: const Icon(Icons.copy_rounded),
                      label: const Text('Copy JSON'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _pickAndPreview,
                      icon: const Icon(Icons.upload_file_rounded),
                      label: const Text('Preview Restore'),
                    ),
                  ],
                ),
                if (_status.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(_status),
                ],
              ],
            ),
          ),
          if (p != null) ...[
            const SizedBox(height: 12),
            GlassCard(
              borderColor: AppColors.emerald,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Restore Preview (Schema v${p.schemaVersion})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text('Exported: ${p.exportedAt}'),
                  Text(
                    'Records: ${p.countsByStore.entries.where((e) => e.value > 0).map((e) => '${e.key}: ${e.value}').join(', ')}',
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _applyRestore,
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Confirm & Apply Restore'),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _preview = null),
                        child: const Text('Cancel Preview'),
                      ),
                    ],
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

/// #97-#104, #107 SmartSync, SyncGuard, Connection Monitor & Cloud Quotas.
class SyncScreen extends ConsumerStatefulWidget {
  const SyncScreen({super.key});

  @override
  ConsumerState<SyncScreen> createState() => _SyncScreenState();
}

class _SyncScreenState extends ConsumerState<SyncScreen> {
  ConnectionHealthSnapshot? _health;
  int _outboxCount = 0;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final h = await ref.read(syncServiceProvider).checkConnection();
    final outbox = await ref
        .read(appDatabaseProvider)
        .listRecords(StorageStores.syncOutbox);
    if (mounted) {
      setState(() {
        _health = h;
        _outboxCount = outbox.length;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(dataEpochProvider, (_, _) => _refresh());
    final prefs = ref.watch(preferencesProvider);
    final h = _health;

    return Scaffold(
      appBar: AppBar(
        title: const Text('SmartSync & SyncGuard'),
        actions: [
          IconButton(
            tooltip: 'Refresh Connection Health',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  h?.statusLabel ?? 'Checking connection...',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text('Pending outbox mutations: $_outboxCount'),
                const Text(
                  'Cloud Usage Protection: 5 MB attachment ceiling · Zero automatic paid upgrades.',
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: prefs.cloudSyncConsent,
                  onChanged: (v) => ref
                      .read(preferencesProvider.notifier)
                      .update(prefs.copyWith(cloudSyncConsent: v)),
                  title: const Text('Explicit Cloud Sync Consent'),
                ),
                const SizedBox(height: 6),
                OutlinedButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('Check Connection & Outbox'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #105 Guest Mode & #106 Optional Account.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final email = ref.watch(syncServiceProvider).currentAccountEmail;
    return Scaffold(
      appBar: AppBar(title: const Text('Guest Mode & Optional Account')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  email == null
                      ? 'Active: Guest Mode (100% Local)'
                      : 'Signed in: $email',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  AppConfig.isCloudConfigured
                      ? 'Supabase Auth configured. Guest data can be migrated after sign-in.'
                      : 'Supabase URL/Anon Key are not configured in this build. Guest Mode provides full offline features with zero registration.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #125 Interactive Guide, #127 Help Center FAQs, #129 Consent-based Feedback.
class HelpCenterScreen extends StatefulWidget {
  const HelpCenterScreen({super.key});

  @override
  State<HelpCenterScreen> createState() => _HelpCenterScreenState();
}

class _HelpCenterScreenState extends State<HelpCenterScreen> {
  String _search = '';
  final _feedbackCtrl = TextEditingController();

  static const _faqs = [
    (
      q: 'Does DeadlineSnap work without internet or an account?',
      a: 'Yes. Guest Mode, SQLite/IndexedDB storage, Calculator, Finance ledger, Calendar, Flashcards, PDF tools, and Built-in Extractive Reviewers all run offline.',
    ),
    (
      q: 'Why are cloud AI providers disabled by default?',
      a: 'Zero-Cost Mode is mandatory by default to protect students from paid API charges and ensure an eligible adult verifies provider age/privacy terms first.',
    ),
    (
      q: 'Can Web/PWA send alarms when the browser is closed?',
      a: 'No. Browsers restrict closed-tab offline alarms. Use Android native APK for scheduled OS notifications, or keep DeadlineSnap open for in-app reminders.',
    ),
    (
      q: 'Does Receipt / GCash Scanner verify payments?',
      a: 'No. It extracts text locally into editable drafts only. DeadlineSnap never connects to GCash, Maya, GoTyme, or banks.',
    ),
  ];

  @override
  void dispose() {
    _feedbackCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = _faqs.where((f) {
      final q = _search.trim().toLowerCase();
      return q.isEmpty ||
          f.q.toLowerCase().contains(q) ||
          f.a.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Help Center & Feedback')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          OutlinedButton.icon(
            onPressed: () => context.go('/onboarding'),
            icon: const Icon(Icons.replay_rounded),
            label: const Text('Replay Interactive Feature Tour'),
          ),
          const SizedBox(height: 12),
          TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'Search offline FAQs...',
            ),
            onChanged: (v) => setState(() => _search = v),
          ),
          const SizedBox(height: 12),
          for (final f in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(f.q, style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text(f.a),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Send Feedback (Consent-Based, No Auto Logs)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _feedbackCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Describe feedback or issue (no sensitive data included)...',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.copy_rounded),
                      onPressed: () {
                        final msg = _feedbackCtrl.text.trim();
                        if (msg.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Write feedback first before copying.'),
                            ),
                          );
                          return;
                        }
                        Clipboard.setData(ClipboardData(text: msg));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Feedback copied to clipboard (zero hidden telemetry sent).',
                            ),
                          ),
                        );
                      },
                      label: const Text('Copy Feedback Text'),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.share_rounded),
                      onPressed: () {
                        final msg = _feedbackCtrl.text.trim();
                        if (msg.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Write feedback first before sharing.'),
                            ),
                          );
                          return;
                        }
                        Share.share(msg, subject: 'DeadlineSnap Feedback');
                      },
                      label: const Text('Share'),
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

/// #149 About, Licenses & #150 Application Updates.
class AboutAndUpdatesScreen extends StatelessWidget {
  const AboutAndUpdatesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About, Licenses & Updates')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${AppConfig.appName} v${AppConfig.appVersion}+${AppConfig.buildNumber}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Hybrid Multi-AI Student Life OS · Zero-Cost Mode Active.',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.tonal(
                      onPressed: () => showLicensePage(
                        context: context,
                        applicationName: AppConfig.appName,
                        applicationVersion: AppConfig.appVersion,
                      ),
                      child: const Text('View Open-Source Licenses'),
                    ),
                    OutlinedButton(
                      onPressed: () async {
                        if (AppConfig.releaseMetadataUrl.isEmpty) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'No external release metadata URL configured; updates are user-controlled.',
                              ),
                            ),
                          );
                          return;
                        }
                        await launchUrl(
                          Uri.parse(AppConfig.releaseMetadataUrl),
                        );
                      },
                      child: const Text('Check Release Metadata'),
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
