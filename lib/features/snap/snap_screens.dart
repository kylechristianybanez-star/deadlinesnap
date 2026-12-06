import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';
import '../../domain/models/app_models.dart';
import '../../domain/nlp/language_intelligence.dart';
import '../../platform/ocr_adapter.dart';
import '../../platform/speech_adapter.dart';
import '../finance/finance_screens.dart';

const _uuid = Uuid();

/// #1 SmartSnap, #2 Announcement Scanner, #3 Extraction, #9 Language Intelligence, #17 Requirements.
class AnnouncementScannerScreen extends ConsumerStatefulWidget {
  const AnnouncementScannerScreen({super.key});

  @override
  ConsumerState<AnnouncementScannerScreen> createState() =>
      _AnnouncementScannerScreenState();
}

class _AnnouncementScannerScreenState
    extends ConsumerState<AnnouncementScannerScreen> {
  final _ocr = createPlatformOcrAdapter();
  final _picker = ImagePicker();
  final _textCtrl = TextEditingController();
  final _titleCtrl = TextEditingController();

  Uint8List? _previewBytes;
  bool _scanning = false;
  String? _statusMsg;
  ExtractedAnnouncementDraft? _draft;
  DateTime? _overrideDueDate;

  Future<void> _pickAndScan(ImageSource source) async {
    try {
      final file = await _picker.pickImage(source: source, maxWidth: 2048);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > 15 * 1024 * 1024) {
        if (mounted) {
          setState(() => _statusMsg = 'Image exceeds 15 MB safety limit.');
        }
        return;
      }
      setState(() {
        _previewBytes = bytes;
        _scanning = true;
        _statusMsg = 'Running local OCR...';
      });

      final res = await _ocr.extractTextFromBytes(bytes, filePath: file.path);
      if (!mounted) return;
      setState(() {
        _scanning = false;
        if (res.ok) {
          _textCtrl.text = res.text;
          _statusMsg =
              'Extracted via ${res.engineName}. Review & confirm below.';
          _analyzeText();
        } else {
          _statusMsg = res.errorMessage ?? 'OCR fallback: enter text manually.';
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _scanning = false;
          _statusMsg =
              'Camera/gallery unavailable ($e). Use manual text input.';
        });
      }
    }
  }

  Future<void> _rotatePreview() async {
    final bytes = _previewBytes;
    if (bytes == null) return;
    final decoded = img.decodeImage(bytes);
    if (decoded == null) return;
    final rotated = img.copyRotate(decoded, angle: 90);
    final nextBytes = Uint8List.fromList(img.encodeJpg(rotated, quality: 90));
    setState(() {
      _previewBytes = nextBytes;
      _scanning = true;
      _statusMsg = 'Rotated 90° — re-scanning locally...';
    });
    final res = await _ocr.extractTextFromBytes(nextBytes);
    if (!mounted) return;
    setState(() {
      _scanning = false;
      if (res.ok && res.text.trim().isNotEmpty) {
        _textCtrl.text = res.text;
        _statusMsg = 'Re-scanned after rotation via ${res.engineName}.';
        _analyzeText();
      } else {
        _statusMsg = 'Rotated 90°. Edit draft text below if needed.';
      }
    });
  }

  void _analyzeText() {
    final draft = LanguageIntelligence.parseAnnouncement(_textCtrl.text);
    setState(() {
      _draft = draft;
      if (_titleCtrl.text.trim().isEmpty) {
        _titleCtrl.text = draft.suggestedTitle;
      }
    });
  }

  Future<void> _confirmAndSave() async {
    final draft =
        _draft ?? LanguageIntelligence.parseAnnouncement(_textCtrl.text);
    final now = DateTime.now().toUtc();
    final annId = _uuid.v4();
    final title = _titleCtrl.text.trim().isEmpty
        ? draft.suggestedTitle
        : _titleCtrl.text.trim();

    await ref
        .read(announcementsProvider.notifier)
        .upsert(
          AnnouncementModel(
            id: annId,
            title: title,
            rawText: _textCtrl.text.trim(),
            sourceLabel: _previewBytes != null
                ? 'Scanned Image + Draft'
                : 'Manual Text',
            detectedDates: draft.detectedDates
                .map((d) => d.toIso8601String())
                .toList(),
            detectedAmountsCentavos: draft.detectedAmountsCentavos,
            detectedRequirements: draft.requirements,
            createdAt: now,
          ),
        );

    final task = TaskModel(
      id: _uuid.v4(),
      title: title,
      notes: _textCtrl.text.trim(),
      dueDate:
          _overrideDueDate ??
          (draft.detectedDates.isNotEmpty ? draft.detectedDates.first : null),
      subtasks: draft.requirements
          .map((r) => SubtaskItem(id: _uuid.v4(), title: r))
          .toList(),
      sourceAnnouncementId: annId,
      createdAt: now,
      updatedAt: now,
    );
    await ref.read(tasksProvider.notifier).upsert(task);
    await recordTaskHistory(ref, task, 'created_from_snap');

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Saved to Announcement Vault & created Task draft!'),
        ),
      );
    }
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    _titleCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    return Scaffold(
      appBar: AppBar(
        title: const Text('SmartSnap & Announcement OCR'),
        actions: [
          IconButton(
            tooltip: 'Announcement Vault',
            onPressed: () => context.push('/academic/vault'),
            icon: const Icon(Icons.campaign_rounded),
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
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _scanning
                          ? null
                          : () => _pickAndScan(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_rounded),
                      label: const Text('Camera'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _scanning
                          ? null
                          : () => _pickAndScan(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_rounded),
                      label: const Text('Gallery / File'),
                    ),
                    if (_previewBytes != null)
                      OutlinedButton.icon(
                        onPressed: _scanning ? null : _rotatePreview,
                        icon: const Icon(Icons.rotate_right_rounded),
                        label: const Text('Rotate 90°'),
                      ),
                    if (_previewBytes != null || _textCtrl.text.isNotEmpty)
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _previewBytes = null;
                          _textCtrl.clear();
                          _titleCtrl.clear();
                          _draft = null;
                          _overrideDueDate = null;
                          _statusMsg = null;
                        }),
                        icon: const Icon(Icons.clear_rounded),
                        label: const Text('Clear'),
                      ),
                  ],
                ),
                if (_scanning) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(),
                ],
                if (_statusMsg != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _statusMsg!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
                if (_previewBytes != null) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      _previewBytes!,
                      height: 170,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Title (Editable)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _textCtrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Announcement Text (EN / Filipino / Taglish)',
                    hintText: 'Paste or scan e.g. "CS 101 Lab Report ipasa sa Biyernes ₱150 printing fee - Bring ID"',
                  ),
                  onChanged: (_) => _analyzeText(),
                ),
                const SizedBox(height: 10),
                FilledButton.tonalIcon(
                  onPressed: _analyzeText,
                  icon: const Icon(Icons.auto_awesome_rounded),
                  label: const Text('Extract Dates, Amounts & Requirements'),
                ),
              ],
            ),
          ),
          if (draft != null) ...[
            const SizedBox(height: 12),
            GlassCard(
              borderColor: draft.hasAmbiguousDate
                  ? AppColors.amber
                  : AppColors.cyan,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Extracted Draft · Confidence: ${draft.confidenceLabel}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  if (draft.hasAmbiguousDate)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'Ambiguous slash date (MM/DD vs DD/MM) detected — please verify before saving.',
                        style: TextStyle(color: AppColors.amber),
                      ),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    'Dates: ${draft.detectedDates.isEmpty ? "None" : draft.detectedDates.map(AppStrings.formatDate).join(", ")}',
                  ),
                  Text(
                    'Amounts: ${draft.detectedAmountsCentavos.isEmpty ? "None" : draft.detectedAmountsCentavos.map(AppStrings.formatPhpFromCentavos).join(", ")}',
                  ),
                  Text(
                    'Requirements (${draft.requirements.length}): ${draft.requirements.join(" | ")}',
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.event_rounded, size: 16),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate:
                                _overrideDueDate ??
                                (draft.detectedDates.isNotEmpty
                                    ? draft.detectedDates.first
                                    : DateTime.now()),
                            firstDate: DateTime(2020),
                            lastDate: DateTime(2035),
                          );
                          if (picked != null) {
                            setState(() => _overrideDueDate = picked);
                          }
                        },
                        label: Text(
                          _overrideDueDate != null
                              ? 'Due: ${AppStrings.formatDate(_overrideDueDate!)}'
                              : 'Pick Due Date',
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: _textCtrl.text.trim().isEmpty
                            ? null
                            : _confirmAndSave,
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Confirm & Save to Vault + Task'),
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

/// #4 SnapMerge — merge & deduplicate multiple screenshot texts.
class SnapMergeScreen extends StatefulWidget {
  const SnapMergeScreen({super.key});

  @override
  State<SnapMergeScreen> createState() => _SnapMergeScreenState();
}

class _SnapMergeScreenState extends State<SnapMergeScreen> {
  final _ocr = createPlatformOcrAdapter();
  final _picker = ImagePicker();
  final List<TextEditingController> _ctrls = [
    TextEditingController(),
    TextEditingController(),
  ];
  String _merged = '';

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _scanIntoSlot() async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final res = await _ocr.extractTextFromBytes(bytes, filePath: picked.path);
      if (!mounted || !res.ok || res.text.trim().isEmpty) return;
      setState(() {
        final emptyIdx = _ctrls.indexWhere((c) => c.text.trim().isEmpty);
        if (emptyIdx != -1) {
          _ctrls[emptyIdx].text = res.text;
        } else {
          _ctrls.add(TextEditingController(text: res.text));
        }
      });
    } catch (_) {}
  }

  void _addCapture() {
    setState(() => _ctrls.add(TextEditingController()));
  }

  void _removeCapture(int index) {
    if (_ctrls.length <= 2) return;
    final c = _ctrls.removeAt(index);
    c.dispose();
    setState(() {});
  }

  void _clearAll() {
    for (final c in _ctrls) {
      c.clear();
    }
    setState(() => _merged = '');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SnapMerge (Deduplicate Text)'),
        actions: [
          IconButton(
            tooltip: 'SmartUpdate Diff Check',
            onPressed: () => context.push('/snap/update'),
            icon: const Icon(Icons.difference_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MULTI-CAPTURE DEDUPLICATOR',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.cyan,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Merge Overlapping Slides & Screenshots',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  '${_ctrls.length} capture slots active. Overlapping lines are merged in exact reading order.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (int i = 0; i < _ctrls.length; i++) ...[
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.layers_rounded,
                        size: 18,
                        color: AppColors.cyan,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Capture / Screenshot ${i + 1}',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      if (_ctrls.length > 2)
                        IconButton(
                          tooltip: 'Remove capture slot',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => _removeCapture(i),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _ctrls[i],
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: 'Paste screenshot or slide text ${i + 1}...',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => setState(() {
                  _merged = LanguageIntelligence.mergeCaptures(
                    _ctrls.map((c) => c.text).toList(),
                  );
                }),
                icon: const Icon(Icons.merge_rounded),
                label: const Text('Merge & Deduplicate Preserving Order'),
              ),
              OutlinedButton.icon(
                onPressed: _scanIntoSlot,
                icon: const Icon(Icons.document_scanner_rounded),
                label: const Text('Scan Screenshot'),
              ),
              OutlinedButton.icon(
                onPressed: _addCapture,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add Capture'),
              ),
              TextButton.icon(
                onPressed: _clearAll,
                icon: const Icon(Icons.clear_all_rounded),
                label: const Text('Clear'),
              ),
            ],
          ),
          if (_merged.isNotEmpty) ...[
            const SizedBox(height: 12),
            GlassCard(
              borderColor: AppColors.emerald,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_outline_rounded,
                        color: AppColors.emerald,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Merged Result',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy merged text',
                        icon: const Icon(Icons.copy_rounded, size: 18),
                        onPressed: () {
                          Clipboard.setData(ClipboardData(text: _merged));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Copied merged text.'),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SelectableText(_merged),
                  const SizedBox(height: 10),
                  FilledButton.tonalIcon(
                    onPressed: () => context.push(
                      '/academic/reviewer',
                      extra: {
                        'title': 'Merged Captures',
                        'sourceText': _merged,
                      },
                    ),
                    icon: const Icon(Icons.auto_fix_high_rounded),
                    label: const Text('Send to Reviewer Maker'),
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

/// #5 SmartUpdate — detect deadline changes/cancellations and confirm diff.
class SmartUpdateScreen extends ConsumerStatefulWidget {
  const SmartUpdateScreen({super.key});

  @override
  ConsumerState<SmartUpdateScreen> createState() => _SmartUpdateScreenState();
}

class _SmartUpdateScreenState extends ConsumerState<SmartUpdateScreen> {
  final _ctrl = TextEditingController();
  List<SmartUpdateDiff> _diffs = [];

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('SmartUpdate Diff Check')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _ctrl,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Updated Announcement Text',
              hintText: 'e.g., "CS 101 Lab deadline moved to Dec 20" or "Thesis defense cancelled"',
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                icon: const Icon(Icons.difference_rounded),
                onPressed: () {
                  setState(() {
                    _diffs = LanguageIntelligence.detectTaskUpdates(
                      newAnnouncementText: _ctrl.text,
                      existingTasks: tasks,
                    );
                  });
                },
                label: const Text('Check Matching Tasks for Changes'),
              ),
              if (_ctrl.text.isNotEmpty || _diffs.isNotEmpty)
                TextButton.icon(
                  icon: const Icon(Icons.clear_rounded),
                  onPressed: () => setState(() {
                    _ctrl.clear();
                    _diffs = [];
                  }),
                  label: const Text('Clear'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_diffs.isEmpty)
            const GlassCard(
              child: Text(
                'No matching deadline shifts or cancellations detected.',
              ),
            )
          else
            for (int di = 0; di < _diffs.length; di++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassCard(
                  borderColor: AppColors.amber,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _diffs[di].changeSummary,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.check_rounded),
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final d = _diffs[di];
                          final prev = d.task;
                          final next = d.proposeCancel
                              ? d.task.copyWith(
                                  status: TaskStatus.archived,
                                  updatedAt: DateTime.now().toUtc(),
                                  version: d.task.version + 1,
                                )
                              : d.task.copyWith(
                                  dueDate: d.proposedDueDate,
                                  updatedAt: DateTime.now().toUtc(),
                                  version: d.task.version + 1,
                                );
                          await ref.read(tasksProvider.notifier).upsert(next);
                          await recordTaskHistory(ref, next, 'smart_update');
                          if (mounted) {
                            setState(() => _diffs.removeAt(di));
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text('Updated "${prev.title}".'),
                                action: SnackBarAction(
                                  label: 'Undo',
                                  onPressed: () async {
                                    await ref
                                        .read(tasksProvider.notifier)
                                        .upsert(prev);
                                    await recordTaskHistory(
                                      ref,
                                      prev,
                                      'smart_update_undo',
                                    );
                                  },
                                ),
                              ),
                            );
                          }
                        },
                        label: const Text('Confirm & Apply Change'),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// #6 SmartVoice & #47 VoiceFinance (consent-gated mic + typing fallback).
class SmartVoiceScreen extends ConsumerStatefulWidget {
  const SmartVoiceScreen({super.key});

  @override
  ConsumerState<SmartVoiceScreen> createState() => _SmartVoiceScreenState();
}

class _SmartVoiceScreenState extends ConsumerState<SmartVoiceScreen> {
  final _speech = SpeechAdapter();
  final _transcriptCtrl = TextEditingController();
  bool _recording = false;
  String? _status;

  Future<void> _toggleMic() async {
    if (_recording) {
      await _speech.stopListening();
      setState(() => _recording = false);
      return;
    }

    final prefs = ref.read(preferencesProvider);
    if (!prefs.voiceOnlineConsent) {
      final agree = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Voice Processing Disclosure'),
          content: const Text(
            'Speech recognition relies on your device or browser speech service, which may process audio online depending on your OS/browser. You can always type instead. Allow microphone speech input?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Type Instead'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Allow'),
            ),
          ],
        ),
      );
      if (agree != true || !mounted) return;
      await ref
          .read(preferencesProvider.notifier)
          .update(prefs.copyWith(voiceOnlineConsent: true));
    }

    try {
      setState(() {
        _recording = true;
        _status = 'Listening...';
      });
      await _speech.startListening(
        onResult: (text, finalResult) {
          if (!mounted) return;
          setState(() {
            _transcriptCtrl.text = text;
            if (finalResult) {
              _recording = false;
              _status = 'Captured speech draft.';
            }
          });
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _recording = false;
          _status = '$e';
        });
      }
    }
  }

  @override
  void dispose() {
    _speech.stopListening();
    _transcriptCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final financeDraft = LanguageIntelligence.parseVoiceFinanceDraft(
      _transcriptCtrl.text,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('SmartVoice & VoiceFinance')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              children: [
                IconButton.filled(
                  iconSize: 38,
                  onPressed: _toggleMic,
                  icon: Icon(
                    _recording ? Icons.stop_rounded : Icons.mic_rounded,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _recording
                      ? 'Recording active — tap Stop when done'
                      : (_status ?? 'Tap Mic or type in English/Taglish below'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _transcriptCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Spoken / Typed Draft',
                    hintText: 'e.g., "Gumastos ng 120 sa lunch" or "Submit essay bukas"',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                icon: const Icon(Icons.payments_rounded),
                onPressed: _transcriptCtrl.text.trim().isEmpty
                    ? null
                    : () => showConfirmedTransactionDialog(
                        context: context,
                        ref: ref,
                        initialType: financeDraft.type,
                        initialCentavos: financeDraft.centavos,
                        initialTitle: financeDraft.title,
                        initialCategory: financeDraft.category,
                      ),
                label: Text(
                  'Confirm as ${financeDraft.type.name} (${financeDraft.category})',
                ),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.add_task_rounded),
                onPressed: _transcriptCtrl.text.trim().isEmpty
                    ? null
                    : () async {
                        final parsed = LanguageIntelligence.parseAnnouncement(
                          _transcriptCtrl.text,
                        );
                        final now = DateTime.now().toUtc();
                        final t = TaskModel(
                          id: _uuid.v4(),
                          title: parsed.suggestedTitle,
                          dueDate: parsed.detectedDates.isNotEmpty
                              ? parsed.detectedDates.first
                              : null,
                          createdAt: now,
                          updatedAt: now,
                        );
                        await ref.read(tasksProvider.notifier).upsert(t);
                        await recordTaskHistory(
                          ref,
                          t,
                          'created_from_voice',
                        );
                        setState(() => _transcriptCtrl.clear());
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Task saved from voice!'),
                            ),
                          );
                        }
                      },
                label: const Text('Save as Task'),
              ),
              if (_transcriptCtrl.text.isNotEmpty)
                TextButton.icon(
                  onPressed: () => setState(() => _transcriptCtrl.clear()),
                  icon: const Icon(Icons.clear_rounded),
                  label: const Text('Clear'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// #7 AskSnap (strictly grounded local assistant) & #8 Voice Response (TTS with Stop).
class AskSnapScreen extends ConsumerStatefulWidget {
  const AskSnapScreen({super.key});

  @override
  ConsumerState<AskSnapScreen> createState() => _AskSnapScreenState();
}

class _AskSnapScreenState extends ConsumerState<AskSnapScreen> {
  final _queryCtrl = TextEditingController();
  final _speech = SpeechAdapter();
  String _answer = '';

  static const _quickPrompts = [
    'What are my upcoming deadlines?',
    'What exams do I have this week?',
    'How much have I spent this month?',
    'What tasks are overdue?',
  ];

  @override
  void dispose() {
    _speech.stopSpeaking();
    _queryCtrl.dispose();
    super.dispose();
  }

  void _runQuery(
    List<TaskModel> tasks,
    List<ScheduleEntryModel> schedules,
    List<LedgerTransactionModel> txs, [
    String? overridePrompt,
  ]) {
    if (overridePrompt != null) {
      _queryCtrl.text = overridePrompt;
    }
    setState(() {
      _answer = LanguageIntelligence.answerLocalQuery(
        query: _queryCtrl.text,
        tasks: tasks,
        schedules: schedules,
        transactions: txs,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider);
    final schedules = ref.watch(schedulesProvider);
    final txs = ref.watch(transactionsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('AskSnap (Grounded Local Assistant)')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'LOCAL GROUNDED ENGINE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.cyan,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Ask About Your Own Data Instantly',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Tasks',
                        value: '${tasks.length}',
                        icon: Icons.task_alt_rounded,
                        accent: AppColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Schedules',
                        value: '${schedules.length}',
                        icon: Icons.calendar_month_rounded,
                        accent: AppColors.violet,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Ledger',
                        value: '${txs.length}',
                        icon: Icons.account_balance_wallet_rounded,
                        accent: AppColors.emerald,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _queryCtrl,
            decoration: const InputDecoration(
              labelText: 'Ask about your tasks, schedule, or expenses',
              hintText: 'e.g., "What are my upcoming deadlines?"',
              prefixIcon: Icon(Icons.search_rounded),
            ),
            onSubmitted: (_) => _runQuery(tasks, schedules, txs),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in _quickPrompts)
                ActionChip(
                  avatar: const Icon(Icons.bolt_rounded, size: 16),
                  label: Text(p),
                  onPressed: () => _runQuery(tasks, schedules, txs, p),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _runQuery(tasks, schedules, txs),
                icon: const Icon(Icons.auto_awesome_rounded),
                label: const Text('Ask Local Data'),
              ),
              if (_answer.isNotEmpty) ...[
                OutlinedButton.icon(
                  onPressed: () => _speech.speak(_answer),
                  icon: const Icon(Icons.volume_up_rounded),
                  label: const Text('Read Aloud'),
                ),
                TextButton.icon(
                  onPressed: _speech.stopSpeaking,
                  icon: const Icon(Icons.stop_circle_outlined),
                  label: const Text('Stop Voice'),
                ),
                IconButton(
                  tooltip: 'Copy answer',
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _answer));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Answer copied.')),
                    );
                  },
                ),
                IconButton(
                  tooltip: 'Clear answer',
                  icon: const Icon(Icons.clear_rounded),
                  onPressed: () {
                    _speech.stopSpeaking();
                    setState(() => _answer = '');
                  },
                ),
              ],
            ],
          ),
          if (_answer.isNotEmpty) ...[
            const SizedBox(height: 12),
            GlassCard(
              borderColor: AppColors.cyan,
              child: SelectableText(_answer),
            ),
          ],
        ],
      ),
    );
  }
}

/// #45 Receipt Scanner & #46 Payment Screenshot Scanner (draft only, no verification).
class ReceiptScannerScreen extends ConsumerStatefulWidget {
  const ReceiptScannerScreen({super.key});

  @override
  ConsumerState<ReceiptScannerScreen> createState() =>
      _ReceiptScannerScreenState();
}

class _ReceiptScannerScreenState extends ConsumerState<ReceiptScannerScreen> {
  final _ocr = createPlatformOcrAdapter();
  final _picker = ImagePicker();
  final _rawCtrl = TextEditingController();
  Uint8List? _imageBytes;
  bool _scanning = false;
  String _status =
      'Import a receipt or GCash/Maya screenshot. Parsed locally as an editable draft only — DeadlineSnap never accesses accounts or verifies payments.';

  Future<void> _scan(ImageSource source) async {
    try {
      final f = await _picker.pickImage(source: source, maxWidth: 2048);
      if (f == null) return;
      final bytes = await f.readAsBytes();
      if (bytes.length > 15 * 1024 * 1024) {
        if (mounted) {
          setState(() => _status = 'Image exceeds 15 MB safety limit.');
        }
        return;
      }
      setState(() {
        _imageBytes = bytes;
        _scanning = true;
        _status = 'Running local receipt OCR...';
      });
      final res = await _ocr.extractTextFromBytes(bytes, filePath: f.path);
      if (!mounted) return;
      setState(() {
        _scanning = false;
        if (res.ok) {
          _rawCtrl.text = res.text;
          _status = 'Extracted via ${res.engineName}. Confirm amounts below.';
        } else {
          _status = res.errorMessage ?? 'Enter receipt text manually.';
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _scanning = false;
          _status = 'Picker unavailable: $e';
        });
      }
    }
  }

  Future<void> _rotateImage() async {
    final src = _imageBytes;
    if (src == null) return;
    final decoded = img.decodeImage(src);
    if (decoded == null) return;
    setState(() {
      _scanning = true;
      _status = 'Rotating 90° and re-scanning...';
    });
    final rotated = img.copyRotate(decoded, angle: 90);
    final nextBytes = Uint8List.fromList(img.encodePng(rotated));
    final res = await _ocr.extractTextFromBytes(nextBytes);
    if (!mounted) return;
    setState(() {
      _scanning = false;
      _imageBytes = nextBytes;
      if (res.ok && res.text.trim().isNotEmpty) {
        _rawCtrl.text = res.text;
        _status = 'Rotated 90° and re-scanned via ${res.engineName}.';
      } else {
        _status = 'Rotated 90°. Edit draft text if needed.';
      }
    });
  }

  @override
  void dispose() {
    _rawCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parsed = LanguageIntelligence.parseAnnouncement(_rawCtrl.text);
    final totalCentavos = parsed.detectedAmountsCentavos.isNotEmpty
        ? parsed.detectedAmountsCentavos.reduce((a, b) => a > b ? a : b)
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Receipt & Screenshot Scanner'),
        actions: [
          IconButton(
            tooltip: 'Receipt Vault',
            onPressed: () => context.push('/finance/receipts'),
            icon: const Icon(Icons.receipt_long_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'RECEIPT & TRANSFER PARSER',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.cyan,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  totalCentavos != null
                      ? 'Detected: ${AppStrings.formatPhpFromCentavos(totalCentavos)}'
                      : 'Scan Paper Receipt or E-Wallet Draft',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(_status, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => _scan(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_rounded),
                      label: const Text('Snap Receipt'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _scan(ImageSource.gallery),
                      icon: const Icon(Icons.image_rounded),
                      label: const Text('Import Screenshot'),
                    ),
                    if (_imageBytes != null)
                      OutlinedButton.icon(
                        onPressed: _scanning ? null : _rotateImage,
                        icon: const Icon(Icons.rotate_right_rounded),
                        label: const Text('Rotate 90°'),
                      ),
                    if (_imageBytes != null || _rawCtrl.text.isNotEmpty)
                      TextButton.icon(
                        onPressed: () => setState(() {
                          _imageBytes = null;
                          _rawCtrl.clear();
                        }),
                        icon: const Icon(Icons.clear_rounded),
                        label: const Text('Clear'),
                      ),
                  ],
                ),
                if (_scanning) ...[
                  const SizedBox(height: 10),
                  const LinearProgressIndicator(),
                ],
                if (_imageBytes != null) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      _imageBytes!,
                      height: 180,
                      width: double.infinity,
                      fit: BoxFit.contain,
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextField(
                  controller: _rawCtrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Receipt / Payment Text Draft',
                    hintText: 'e.g., Mercury Drugstore Total PHP 245.50',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => showConfirmedTransactionDialog(
                        context: context,
                        ref: ref,
                        initialType: TransactionType.expense,
                        initialTitle: parsed.suggestedTitle,
                        initialCentavos: totalCentavos,
                        initialNotes: 'Receipt Draft (Unverified Screenshot)',
                      ),
                      icon: const Icon(Icons.north_east_rounded),
                      label: Text(
                        totalCentavos != null
                            ? 'Confirm Expense (${AppStrings.formatPhpFromCentavos(totalCentavos)})'
                            : 'Confirm Expense',
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => showConfirmedTransactionDialog(
                        context: context,
                        ref: ref,
                        initialType: TransactionType.income,
                        initialTitle: parsed.suggestedTitle,
                        initialCentavos: totalCentavos,
                        initialCategory: 'Allowance',
                        initialNotes:
                            'Receipt / Transfer Draft (Unverified Screenshot)',
                      ),
                      icon: const Icon(Icons.south_west_rounded),
                      label: const Text('Confirm as Income'),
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
