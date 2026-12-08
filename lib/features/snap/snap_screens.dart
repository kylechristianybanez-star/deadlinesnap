import 'dart:math' as math;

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
import '../../domain/academic/academic_engines.dart';
import '../../domain/models/app_models.dart';
import '../../domain/nlp/language_intelligence.dart';
import '../../platform/ocr_adapter.dart';
import '../../platform/speech_adapter.dart';
import '../finance/finance_screens.dart';

const _uuid = Uuid();

/// #1 SmartSnap, #2 Announcement Scanner, #3 Extraction, #9 Language Intelligence, #17 Requirements.
class AnnouncementScannerScreen extends ConsumerStatefulWidget {
  const AnnouncementScannerScreen({super.key, this.initialText});

  final String? initialText;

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
  bool _saving = false;
  bool _titleManuallyEdited = false;
  String? _statusMsg;
  ExtractedAnnouncementDraft? _draft;
  DateTime? _overrideDueDate;

  @override
  void initState() {
    super.initState();
    final init = widget.initialText?.trim();
    if (init != null && init.isNotEmpty) {
      _textCtrl.text = init;
      _draft = LanguageIntelligence.parseAnnouncement(init);
      _titleCtrl.text = _draft!.suggestedTitle;
    }
  }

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
      _draft = null;
      _overrideDueDate = null;
      _titleManuallyEdited = false;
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
      if (!_titleManuallyEdited || _titleCtrl.text.trim().isEmpty) {
        _titleCtrl.text = draft.suggestedTitle;
      }
    });
  }

  Future<void> _confirmAndSave() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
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

      final dueDate =
          _overrideDueDate ??
          (draft.detectedDates.isNotEmpty ? draft.detectedDates.first : null);
      final taskDraft = TaskModel(
        id: _uuid.v4(),
        title: title,
        notes: _textCtrl.text.trim(),
        dueDate: dueDate,
        subtasks: draft.requirements
            .map((r) => SubtaskItem(id: _uuid.v4(), title: r))
            .toList(),
        sourceAnnouncementId: annId,
        createdAt: now,
        updatedAt: now,
      );
      final task = taskDraft.copyWith(
        priority: SmartPriorityEngine.evaluate(taskDraft).effectivePriority,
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
    } finally {
      if (mounted) setState(() => _saving = false);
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
                          _titleManuallyEdited = false;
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
                  onChanged: (v) =>
                      _titleManuallyEdited = v.trim().isNotEmpty,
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
                        onPressed: (_saving || _textCtrl.text.trim().isEmpty)
                            ? null
                            : _confirmAndSave,
                        icon: const Icon(Icons.check_rounded),
                        label: const Text('Confirm & Save to Vault + Task'),
                      ),
                      if (draft.suggestedEventKind != null)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.event_available_rounded),
                          onPressed: () async {
                            final kind = draft.suggestedEventKind!;
                            final rawDate =
                                _overrideDueDate ??
                                (draft.detectedDates.isNotEmpty
                                    ? draft.detectedDates.first.toLocal()
                                    : DateTime.now());
                            final dateOnly = DateTime(
                              rawDate.year,
                              rawDate.month,
                              rawDate.day,
                            );
                            final startMin =
                                draft.detectedTimeMinutes ?? 9 * 60;
                            final title = _titleCtrl.text.trim().isEmpty
                                ? draft.suggestedTitle
                                : _titleCtrl.text.trim();
                            await ref
                                .read(schedulesProvider.notifier)
                                .upsert(
                                  ScheduleEntryModel(
                                    id: _uuid.v4(),
                                    title: title,
                                    dayOfWeek: dateOnly.weekday,
                                    startMinutes: startMin,
                                    endMinutes: (startMin + 60).clamp(
                                      startMin + 15,
                                      23 * 60 + 59,
                                    ),
                                    kind: kind,
                                    specificDate: dateOnly,
                                    updatedAt: DateTime.now().toUtc(),
                                  ),
                                );
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Added ${kind.toUpperCase()} to SmartCalendar.',
                                  ),
                                  action: SnackBarAction(
                                    label: 'Calendar',
                                    onPressed: () =>
                                        context.push('/academic/schedule'),
                                  ),
                                ),
                              );
                            }
                          },
                          label: Text(
                            'Add ${draft.suggestedEventKind!.toUpperCase()} to Calendar',
                          ),
                        ),
                      if (draft.detectedAmountsCentavos.isNotEmpty)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.payments_rounded),
                          onPressed: () => showConfirmedTransactionDialog(
                            context: context,
                            ref: ref,
                            initialType: TransactionType.expense,
                            initialCentavos:
                                draft.detectedAmountsCentavos.first,
                            initialTitle: _titleCtrl.text.trim().isEmpty
                                ? draft.suggestedTitle
                                : _titleCtrl.text.trim(),
                            initialCategory: 'School Fees',
                          ),
                          label: Text(
                            'Log Expense (${AppStrings.formatPhpFromCentavos(draft.detectedAmountsCentavos.first)})',
                          ),
                        ),
                      if (draft.isCancellation)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.difference_rounded),
                          onPressed: () => context.push('/snap/update'),
                          label: const Text('Cancellation? Check SmartUpdate'),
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
  bool _scanning = false;

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _scanIntoSlot() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 2048,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final res = await _ocr.extractTextFromBytes(bytes, filePath: picked.path);
      if (!mounted) return;
      if (!res.ok || res.text.trim().isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.errorMessage ?? 'No readable text found in screenshot.',
            ),
          ),
        );
        return;
      }
      setState(() {
        final emptyIdx = _ctrls.indexWhere((c) => c.text.trim().isEmpty);
        if (emptyIdx != -1) {
          _ctrls[emptyIdx].text = res.text;
        } else {
          _ctrls.add(TextEditingController(text: res.text));
        }
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Screenshot OCR failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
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
                onPressed: _scanning ? null : _scanIntoSlot,
                icon: const Icon(Icons.document_scanner_rounded),
                label: Text(_scanning ? 'Scanning...' : 'Scan Screenshot'),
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
          if (_scanning) ...[
            const SizedBox(height: 10),
            const LinearProgressIndicator(),
          ],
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
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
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
                      OutlinedButton.icon(
                        onPressed: () =>
                            context.push('/snap/announcement', extra: _merged),
                        icon: const Icon(Icons.document_scanner_rounded),
                        label: const Text('Send to Scanner'),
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

/// #5 SmartUpdate — detect deadline changes/cancellations and confirm diff.
class SmartUpdateScreen extends ConsumerStatefulWidget {
  const SmartUpdateScreen({super.key});

  @override
  ConsumerState<SmartUpdateScreen> createState() => _SmartUpdateScreenState();
}

class _SmartUpdateScreenState extends ConsumerState<SmartUpdateScreen> {
  final _ctrl = TextEditingController();
  List<SmartUpdateDiff> _diffs = [];
  List<({ScheduleEntryModel entry, String summary, DateTime? newDate, int? newStartMin, bool cancel})>
      _scheduleDiffs = [];
  int? _applyingIndex;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  List<
    ({
      ScheduleEntryModel entry,
      String summary,
      DateTime? newDate,
      int? newStartMin,
      bool cancel,
    })
  >
  _detectScheduleUpdates(
    String text,
    List<ScheduleEntryModel> schedules,
  ) {
    final lower = text.toLowerCase().trim();
    if (lower.isEmpty) return const [];
    final parsed = LanguageIntelligence.parseAnnouncement(text);
    final isCancel = parsed.isCancellation;
    final proposedDate = parsed.detectedDates.isNotEmpty
        ? parsed.detectedDates.first
        : null;
    final proposedMin = parsed.detectedTimeMinutes;
    if (!isCancel && proposedDate == null && proposedMin == null) {
      return const [];
    }
    const stop = {
      'moved',
      'cancelled',
      'canceled',
      'rescheduled',
      'postponed',
      'exam',
      'quiz',
      'class',
      'event',
      'meeting',
      'the',
      'and',
      'for',
      'to',
    };
    final tokens = lower
        .split(RegExp(r'\s+'))
        .map((w) => w.replaceAll(RegExp(r'[^a-z0-9]'), ''))
        .where((w) => w.length > 2 && !stop.contains(w))
        .toSet();
    final out = <
      ({
        ScheduleEntryModel entry,
        String summary,
        DateTime? newDate,
        int? newStartMin,
        bool cancel,
      })
    >[];
    for (final s in schedules) {
      final sLower = s.title.toLowerCase();
      final sTokens = sLower
          .split(RegExp(r'\s+'))
          .map((w) => w.replaceAll(RegExp(r'[^a-z0-9]'), ''))
          .where((w) => w.length > 2 && !stop.contains(w))
          .toSet();
      final hits = sTokens.intersection(tokens).length;
      if (lower.contains(sLower) || hits >= 2 || (sTokens.length == 1 && hits == 1)) {
        final summary = isCancel
            ? 'Cancel/remove "${s.title}" (${s.kind.toUpperCase()})?'
            : 'Update "${s.title}" (${s.kind.toUpperCase()}) -> '
                '${proposedDate != null ? AppStrings.formatDate(proposedDate) : 'keep date'}'
                '${proposedMin != null ? ' at ${proposedMin ~/ 60}:${(proposedMin % 60).toString().padLeft(2, '0')}' : ''}';
        out.add((
          entry: s,
          summary: summary,
          newDate: proposedDate,
          newStartMin: proposedMin,
          cancel: isCancel,
        ));
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider);
    final schedules = ref.watch(schedulesProvider);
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
                    _scheduleDiffs = _detectScheduleUpdates(
                      _ctrl.text,
                      schedules,
                    );
                  });
                },
                label: const Text('Check Tasks & Schedule for Changes'),
              ),
              if (_ctrl.text.isNotEmpty ||
                  _diffs.isNotEmpty ||
                  _scheduleDiffs.isNotEmpty)
                TextButton.icon(
                  icon: const Icon(Icons.clear_rounded),
                  onPressed: () => setState(() {
                    _ctrl.clear();
                    _diffs = [];
                    _scheduleDiffs = [];
                  }),
                  label: const Text('Clear'),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_diffs.isEmpty && _scheduleDiffs.isEmpty)
            const GlassCard(
              child: Text(
                'No matching deadline or schedule changes detected.',
              ),
            )
          else ...[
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
                        onPressed: _applyingIndex == di
                            ? null
                            : () async {
                                setState(() => _applyingIndex = di);
                                try {
                                  final messenger = ScaffoldMessenger.of(
                                    context,
                                  );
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
                                  await ref
                                      .read(tasksProvider.notifier)
                                      .upsert(next);
                                  await recordTaskHistory(
                                    ref,
                                    next,
                                    'smart_update',
                                  );
                                  if (mounted) {
                                    setState(() => _diffs.removeAt(di));
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Updated "${prev.title}".',
                                        ),
                                        action: SnackBarAction(
                                          label: 'Undo',
                                          onPressed: () async {
                                            final undone = prev.copyWith(
                                              updatedAt: DateTime.now().toUtc(),
                                              version: next.version + 1,
                                            );
                                            await ref
                                                .read(tasksProvider.notifier)
                                                .upsert(undone);
                                            await recordTaskHistory(
                                              ref,
                                              undone,
                                              'smart_update_undo',
                                            );
                                          },
                                        ),
                                      ),
                                    );
                                  }
                                } finally {
                                  if (mounted) {
                                    setState(() => _applyingIndex = null);
                                  }
                                }
                              },
                        label: const Text('Confirm & Apply Change'),
                      ),
                    ],
                  ),
                ),
              ),
            for (int si = 0; si < _scheduleDiffs.length; si++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: GlassCard(
                  borderColor: AppColors.cyan,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _scheduleDiffs[si].summary,
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.event_repeat_rounded),
                        onPressed: _applyingIndex == (1000 + si)
                            ? null
                            : () async {
                                setState(() => _applyingIndex = 1000 + si);
                                try {
                                  final messenger = ScaffoldMessenger.of(
                                    context,
                                  );
                                  final sd = _scheduleDiffs[si];
                                  final prev = sd.entry;
                                  if (sd.cancel) {
                                    await ref
                                        .read(schedulesProvider.notifier)
                                        .remove(prev.id);
                                  } else {
                                    final nextDate =
                                        sd.newDate ?? prev.specificDate;
                                    final start =
                                        sd.newStartMin ?? prev.startMinutes;
                                    final dur = (prev.endMinutes -
                                            prev.startMinutes)
                                        .clamp(30, 360);
                                    await ref
                                        .read(schedulesProvider.notifier)
                                        .upsert(
                                          ScheduleEntryModel(
                                            id: prev.id,
                                            title: prev.title,
                                            subjectId: prev.subjectId,
                                            dayOfWeek:
                                                nextDate?.weekday ??
                                                prev.dayOfWeek,
                                            startMinutes: start,
                                            endMinutes: (start + dur).clamp(
                                              start + 15,
                                              23 * 60 + 59,
                                            ),
                                            room: prev.room,
                                            kind: prev.kind,
                                            specificDate: nextDate,
                                            updatedAt: DateTime.now().toUtc(),
                                          ),
                                        );
                                  }
                                  if (mounted) {
                                    setState(
                                      () => _scheduleDiffs.removeAt(si),
                                    );
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          sd.cancel
                                              ? 'Removed "${prev.title}".'
                                              : 'Updated schedule "${prev.title}".',
                                        ),
                                        action: SnackBarAction(
                                          label: 'Undo',
                                          onPressed: () => ref
                                              .read(schedulesProvider.notifier)
                                              .upsert(prev),
                                        ),
                                      ),
                                    );
                                  }
                                } finally {
                                  if (mounted) {
                                    setState(() => _applyingIndex = null);
                                  }
                                }
                              },
                        label: const Text('Apply Schedule Update'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

Future<bool> _ensureVoiceConsent(BuildContext context, WidgetRef ref) async {
  final prefs = ref.read(preferencesProvider);
  if (prefs.voiceOnlineConsent) return true;
  final agree = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      title: const FuturisticDialogHeader(
        icon: Icons.mic_rounded,
        title: 'Voice Processing Disclosure',
        subtitle: 'Microphone & OS/Browser Speech Service',
        accent: AppColors.cyan,
      ),
      content: const Text(
        'Speech recognition uses your device or browser speech service, which may process audio online depending on your OS/browser. You can always type instead. Allow microphone speech input?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('Type Instead'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.of(ctx).pop(true),
          icon: const Icon(Icons.mic_rounded, size: 18),
          label: const Text('Allow Mic'),
        ),
      ],
    ),
  );
  if (agree != true) return false;
  await ref
      .read(preferencesProvider.notifier)
      .update(prefs.copyWith(voiceOnlineConsent: true));
  return true;
}

/// #6 SmartVoice & #47 VoiceFinance (consent-gated mic + typing fallback).
class SmartVoiceScreen extends ConsumerStatefulWidget {
  const SmartVoiceScreen({super.key});

  @override
  ConsumerState<SmartVoiceScreen> createState() => _SmartVoiceScreenState();
}

class _SmartVoiceScreenState extends ConsumerState<SmartVoiceScreen>
    with SingleTickerProviderStateMixin {
  final _speech = SpeechAdapter();
  final _transcriptCtrl = TextEditingController();
  late final AnimationController _pulseCtrl;

  bool _recording = false;
  String? _status;
  String? _errorText;
  String _localeId = 'en-US';
  double _soundLevel = 0.0;
  String _basePrefix = '';
  String _liveHeard = '';

  static const _locales = [
    ('en-US', 'English (US)'),
    ('en-PH', 'English (PH)'),
    ('fil-PH', 'Taglish / FIL'),
  ];

  static const _quickSamples = [
    'Gumastos ng 120 sa lunch',
    'Submit research paper bukas',
    'Received 500 allowance',
    'Printing 85 pesos',
  ];

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  void _stopPulse() {
    if (_pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
    }
    _pulseCtrl.reset();
    _soundLevel = 0.0;
  }

  Future<void> _toggleMic() async {
    if (_recording) {
      await _speech.stopListening();
      if (!mounted) return;
      _stopPulse();
      setState(() {
        _recording = false;
        _status = _transcriptCtrl.text.trim().isNotEmpty
            ? 'Captured speech draft.'
            : 'Recording stopped.';
      });
      return;
    }

    final consented = await _ensureVoiceConsent(context, ref);
    if (!consented || !mounted) return;

    try {
      _basePrefix = _transcriptCtrl.text.trim();
      _pulseCtrl.repeat();
      setState(() {
        _recording = true;
        _errorText = null;
        _liveHeard = '';
        _soundLevel = 0.25;
        _status = 'Listening... speak clearly';
      });
      await _speech.startListening(
        localeId: _localeId,
        onResult: (text, finalResult) {
          if (!mounted) return;
          final heard = text.trim();
          if (heard.isEmpty && _liveHeard.isNotEmpty) {
            if (finalResult) {
              _stopPulse();
              setState(() {
                _recording = false;
                _status = 'Captured speech draft.';
              });
            }
            return;
          }
          final combined = _basePrefix.isEmpty
              ? heard
              : (heard.isEmpty ? _basePrefix : '$_basePrefix $heard');
          setState(() {
            _liveHeard = heard;
            if (combined.isNotEmpty) {
              _transcriptCtrl.value = TextEditingValue(
                text: combined,
                selection: TextSelection.collapsed(offset: combined.length),
              );
            }
            if (finalResult) {
              _stopPulse();
              _recording = false;
              _status = combined.isNotEmpty
                  ? 'Captured speech draft.'
                  : 'No speech captured — try again or type below.';
            }
          });
        },
        onSoundLevelChange: (level) {
          if (!mounted || !_recording) return;
          final normalized = ((level + 2.0) / 12.0).clamp(0.08, 1.0);
          setState(() => _soundLevel = normalized);
        },
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'listening') {
            setState(() {
              _recording = true;
              _status = 'Listening... speak clearly';
            });
          } else if (status == 'done' ||
              status == 'doneNoResult' ||
              status == 'notListening') {
            _stopPulse();
            setState(() {
              _recording = false;
              if (_errorText == null) {
                _status = _transcriptCtrl.text.trim().isNotEmpty
                    ? 'Captured speech draft.'
                    : 'No speech captured — speak closer to mic or type below.';
              }
            });
          }
        },
        onError: (friendly, raw) {
          if (!mounted) return;
          _stopPulse();
          setState(() {
            _recording = false;
            _errorText = friendly;
            _status = friendly;
          });
        },
      );
    } catch (e) {
      if (mounted) {
        _stopPulse();
        final msg = e is StateError
            ? e.message
            : SpeechAdapter.formatFriendlyError('$e');
        setState(() {
          _recording = false;
          _errorText = msg;
          _status = msg;
        });
      }
    }
  }

  @override
  void dispose() {
    _speech.stopListening();
    _pulseCtrl.dispose();
    _transcriptCtrl.dispose();
    super.dispose();
  }

  Widget _buildEqualizer(BuildContext context, bool animate) {
    return SizedBox(
      height: 38,
      child: AnimatedBuilder(
        animation: _pulseCtrl,
        builder: (context, _) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (int i = 0; i < 16; i++)
                Builder(
                  builder: (context) {
                    final wave = _recording && animate
                        ? (0.5 +
                                  0.5 *
                                      math.sin(
                                        (_pulseCtrl.value * 2 * math.pi) +
                                            i * 0.55,
                                      )) *
                              (0.35 + _soundLevel * 0.65)
                        : (_recording ? 0.45 : 0.14);
                    final barHeight = 6.0 + (28.0 * wave.clamp(0.1, 1.0));
                    return Container(
                      width: 5,
                      height: barHeight,
                      margin: const EdgeInsets.symmetric(horizontal: 2.5),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: _recording
                              ? const [AppColors.violet, AppColors.cyan]
                              : [
                                  AppColors.slateMuted.withValues(alpha: 0.35),
                                  AppColors.cyan.withValues(alpha: 0.45),
                                ],
                        ),
                      ),
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final animate = !ref.watch(preferencesProvider).performanceMode;
    final hasText = _transcriptCtrl.text.trim().isNotEmpty;
    final financeDraft = LanguageIntelligence.parseVoiceFinanceDraft(
      _transcriptCtrl.text,
    );
    final taskDraft = LanguageIntelligence.parseAnnouncement(
      _transcriptCtrl.text,
    );

    final statusPillColor = _errorText != null
        ? AppColors.coral
        : (_recording ? AppColors.emerald : AppColors.cyan);
    final statusPillLabel = _errorText != null
        ? 'MIC ISSUE'
        : (_recording ? 'LIVE LISTENING' : 'READY');

    return Scaffold(
      appBar: AppBar(title: const Text('SmartVoice & VoiceFinance')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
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
                        Icons.graphic_eq_rounded,
                        color: AppColors.cyan,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'NEURAL VOICE CAPTURE · SMARTVOICE',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: AppColors.cyan,
                                letterSpacing: 1.2,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: statusPillColor.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: statusPillColor.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.circle,
                              size: 8,
                              color: statusPillColor,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              statusPillLabel,
                              style: TextStyle(
                                color: statusPillColor,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Speak Naturally in English or Taglish',
                    style: Theme.of(
                      context,
                    ).textTheme.titleLarge?.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final loc in _locales)
                        ChoiceChip(
                          avatar: Icon(
                            Icons.translate_rounded,
                            size: 15,
                            color: _localeId == loc.$1
                                ? AppColors.deepSpace
                                : AppColors.cyan,
                          ),
                          label: Text(loc.$2),
                          selected: _localeId == loc.$1,
                          onSelected: _recording
                              ? null
                              : (_) => setState(() => _localeId = loc.$1),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          AnimatedReveal(
            index: 1,
            enabled: animate,
            child: GlassCard(
              borderColor: _recording
                  ? AppColors.cyan.withValues(alpha: 0.75)
                  : AppColors.violet.withValues(alpha: 0.35),
              glowColor: _recording ? AppColors.cyan : AppColors.violet,
              child: Column(
                children: [
                  SizedBox(
                    height: 128,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        if (_recording && animate)
                          AnimatedBuilder(
                            animation: _pulseCtrl,
                            builder: (context, _) {
                              final t1 = _pulseCtrl.value;
                              final t2 = (_pulseCtrl.value + 0.5) % 1.0;
                              return Stack(
                                alignment: Alignment.center,
                                children: [
                                  Transform.scale(
                                    scale: 0.95 + (t1 * 0.65),
                                    child: Container(
                                      width: 82,
                                      height: 82,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: AppColors.cyan.withValues(
                                            alpha: (1 - t1) * 0.65,
                                          ),
                                          width: 2.2,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Transform.scale(
                                    scale: 0.95 + (t2 * 0.65),
                                    child: Container(
                                      width: 82,
                                      height: 82,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: AppColors.violet.withValues(
                                            alpha: (1 - t2) * 0.55,
                                          ),
                                          width: 1.8,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        AnimatedScale(
                          scale: _recording ? 1.08 : 1.0,
                          duration: const Duration(milliseconds: 220),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: _toggleMic,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 240),
                                width: 80,
                                height: 80,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: _recording
                                        ? const [
                                            AppColors.coral,
                                            AppColors.violet,
                                          ]
                                        : const [
                                            AppColors.cyan,
                                            AppColors.violet,
                                          ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          (_recording
                                                  ? AppColors.coral
                                                  : AppColors.cyan)
                                              .withValues(alpha: 0.45),
                                      blurRadius: _recording ? 28 : 16,
                                      spreadRadius: _recording ? 3 : 0,
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  _recording
                                      ? Icons.stop_rounded
                                      : Icons.mic_rounded,
                                  size: 38,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  _buildEqualizer(context, animate),
                  const SizedBox(height: 10),
                  Text(
                    _recording
                        ? 'Listening active — speak cleanly, then tap Stop'
                        : (_status ??
                              'Tap the holographic mic orb or type below'),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: _recording ? AppColors.cyan : null,
                      fontWeight: _recording
                          ? FontWeight.w600
                          : FontWeight.normal,
                    ),
                  ),
                  if (_errorText != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.coral.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.coral.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppColors.coral,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorText!,
                              style: const TextStyle(
                                color: AppColors.coral,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          AnimatedReveal(
            index: 2,
            enabled: animate,
            child: GlassCard(
              borderColor: (_recording || _liveHeard.isNotEmpty)
                  ? AppColors.cyan.withValues(alpha: 0.65)
                  : null,
              glowColor: AppColors.cyan,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.subtitles_rounded,
                        size: 18,
                        color: AppColors.cyan,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Transcript HUD',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                      ),
                      if (hasText) ...[
                        IconButton(
                          tooltip: 'Copy transcript',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.copy_rounded, size: 18),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: _transcriptCtrl.text),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Transcript copied.'),
                              ),
                            );
                          },
                        ),
                        IconButton(
                          tooltip: 'Clear transcript',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () => setState(() {
                            _transcriptCtrl.clear();
                            _liveHeard = '';
                            _basePrefix = '';
                            _errorText = null;
                          }),
                        ),
                      ],
                    ],
                  ),
                  if (_recording || _liveHeard.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.cyan.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.cyan.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _recording
                                ? 'LIVE RECOGNIZED STREAM'
                                : 'LAST CAPTURED VOICE STREAM',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.0,
                              color: AppColors.cyan,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _liveHeard.isNotEmpty
                                ? _liveHeard
                                : 'Waiting for spoken words...',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  TextField(
                    controller: _transcriptCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Spoken / Typed Draft',
                      hintText:
                          'e.g., "Gumastos ng 120 sa lunch" or "Submit essay bukas"',
                      prefixIcon: Icon(Icons.record_voice_over_rounded),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final sample in _quickSamples)
                        ActionChip(
                          avatar: const Icon(Icons.bolt_rounded, size: 15),
                          label: Text(sample),
                          onPressed: () => setState(() {
                            _transcriptCtrl.value = TextEditingValue(
                              text: sample,
                              selection: TextSelection.collapsed(
                                offset: sample.length,
                              ),
                            );
                            _liveHeard = sample;
                            _errorText = null;
                          }),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: !hasText
                ? const SizedBox.shrink()
                : GlassCard(
                    key: const ValueKey('voice_parser_preview'),
                    borderColor: AppColors.emerald.withValues(alpha: 0.45),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.auto_awesome_rounded,
                              size: 18,
                              color: AppColors.emerald,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Instant Structured Preview',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Chip(
                              avatar: const Icon(
                                Icons.payments_rounded,
                                size: 16,
                                color: AppColors.emerald,
                              ),
                              label: Text(
                                '${financeDraft.type.name.toUpperCase()} · ${financeDraft.centavos != null ? AppStrings.formatPhpFromCentavos(financeDraft.centavos!) : 'No amount'} · ${financeDraft.category}',
                              ),
                            ),
                            Chip(
                              avatar: const Icon(
                                Icons.task_alt_rounded,
                                size: 16,
                                color: AppColors.cyan,
                              ),
                              label: Text(
                                'Task: ${taskDraft.suggestedTitle}${taskDraft.detectedDates.isNotEmpty ? ' · ${AppStrings.formatDate(taskDraft.detectedDates.first)}' : ''}',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              icon: const Icon(Icons.payments_rounded),
                              onPressed: () async {
                                final saved =
                                    await showConfirmedTransactionDialog(
                                      context: context,
                                      ref: ref,
                                      initialType: financeDraft.type,
                                      initialCentavos: financeDraft.centavos,
                                      initialTitle: financeDraft.title,
                                      initialCategory: financeDraft.category,
                                    );
                                if (saved && mounted) {
                                  setState(() {
                                    _transcriptCtrl.clear();
                                    _liveHeard = '';
                                  });
                                }
                              },
                              label: Text(
                                'Confirm as ${financeDraft.type.name} (${financeDraft.category})',
                              ),
                            ),
                            OutlinedButton.icon(
                              icon: const Icon(Icons.add_task_rounded),
                              onPressed: () async {
                                final messenger = ScaffoldMessenger.of(context);
                                final now = DateTime.now().toUtc();
                                final draftTask = TaskModel(
                                  id: _uuid.v4(),
                                  title: taskDraft.suggestedTitle,
                                  dueDate: taskDraft.detectedDates.isNotEmpty
                                      ? taskDraft.detectedDates.first
                                      : null,
                                  subtasks: taskDraft.requirements
                                      .map(
                                        (r) => SubtaskItem(
                                          id: _uuid.v4(),
                                          title: r,
                                        ),
                                      )
                                      .toList(),
                                  createdAt: now,
                                  updatedAt: now,
                                );
                                final t = draftTask.copyWith(
                                  priority: SmartPriorityEngine.evaluate(
                                    draftTask,
                                  ).effectivePriority,
                                );
                                await ref
                                    .read(tasksProvider.notifier)
                                    .upsert(t);
                                await recordTaskHistory(
                                  ref,
                                  t,
                                  'created_from_voice',
                                );
                                if (mounted) {
                                  setState(() {
                                    _transcriptCtrl.clear();
                                    _liveHeard = '';
                                  });
                                  messenger.showSnackBar(
                                    const SnackBar(
                                      content: Text('Task saved from voice!'),
                                    ),
                                  );
                                }
                              },
                              label: const Text('Save as Task'),
                            ),
                            if (taskDraft.suggestedEventKind != null)
                              OutlinedButton.icon(
                                icon: const Icon(Icons.event_available_rounded),
                                onPressed: () async {
                                  final messenger = ScaffoldMessenger.of(
                                    context,
                                  );
                                  final kind = taskDraft.suggestedEventKind!;
                                  final rawDate =
                                      taskDraft.detectedDates.isNotEmpty
                                      ? taskDraft.detectedDates.first.toLocal()
                                      : DateTime.now();
                                  final dateOnly = DateTime(
                                    rawDate.year,
                                    rawDate.month,
                                    rawDate.day,
                                  );
                                  final startMin =
                                      taskDraft.detectedTimeMinutes ?? 9 * 60;
                                  await ref
                                      .read(schedulesProvider.notifier)
                                      .upsert(
                                        ScheduleEntryModel(
                                          id: _uuid.v4(),
                                          title: taskDraft.suggestedTitle,
                                          dayOfWeek: dateOnly.weekday,
                                          startMinutes: startMin,
                                          endMinutes: (startMin + 60).clamp(
                                            startMin + 15,
                                            23 * 60 + 59,
                                          ),
                                          kind: kind,
                                          specificDate: dateOnly,
                                          updatedAt: DateTime.now().toUtc(),
                                        ),
                                      );
                                  if (mounted) {
                                    setState(() {
                                      _transcriptCtrl.clear();
                                      _liveHeard = '';
                                    });
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Added ${kind.toUpperCase()} to SmartCalendar.',
                                        ),
                                      ),
                                    );
                                  }
                                },
                                label: Text(
                                  'Add ${taskDraft.suggestedEventKind!.toUpperCase()} to Calendar',
                                ),
                              ),
                          ],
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
  bool _listeningQuery = false;

  static const _quickPrompts = [
    'What are my upcoming deadlines?',
    'What exams do I have this week?',
    'How much have I spent this month?',
    'What tasks are overdue?',
  ];

  @override
  void dispose() {
    _speech.stopListening();
    _speech.stopSpeaking();
    _queryCtrl.dispose();
    super.dispose();
  }

  Future<void> _toggleAskMic() async {
    if (_listeningQuery) {
      await _speech.stopListening();
      if (mounted) setState(() => _listeningQuery = false);
      return;
    }
    final ok = await _ensureVoiceConsent(context, ref);
    if (!ok || !mounted) return;
    setState(() => _listeningQuery = true);
    try {
      await _speech.startListening(
        onResult: (text, finalResult) {
          if (!mounted) return;
          final trimmed = text.trim();
          if (trimmed.isNotEmpty) {
            _queryCtrl.value = TextEditingValue(
              text: trimmed,
              selection: TextSelection.collapsed(offset: trimmed.length),
            );
          }
          setState(() {
            if (finalResult) {
              _listeningQuery = false;
              if (trimmed.isNotEmpty) {
                _answer = LanguageIntelligence.answerLocalQuery(
                  query: trimmed,
                  tasks: ref.read(tasksProvider),
                  schedules: ref.read(schedulesProvider),
                  transactions: ref.read(transactionsProvider),
                );
              }
            }
          });
        },
        onStatus: (status) {
          if (!mounted) return;
          if (status == 'done' ||
              status == 'doneNoResult' ||
              status == 'notListening') {
            setState(() => _listeningQuery = false);
          }
        },
        onError: (friendly, _) {
          if (!mounted) return;
          setState(() => _listeningQuery = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(friendly)),
          );
        },
      );
    } catch (e) {
      if (mounted) {
        setState(() => _listeningQuery = false);
        final msg = e is StateError
            ? e.message
            : SpeechAdapter.formatFriendlyError('$e');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg)),
        );
      }
    }
  }

  void _runQuery([String? overridePrompt]) {
    if (overridePrompt != null) {
      _queryCtrl.text = overridePrompt;
    }
    setState(() {
      _answer = LanguageIntelligence.answerLocalQuery(
        query: _queryCtrl.text,
        tasks: ref.read(tasksProvider),
        schedules: ref.read(schedulesProvider),
        transactions: ref.read(transactionsProvider),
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
            decoration: InputDecoration(
              labelText: 'Ask about your tasks, schedule, or expenses',
              hintText: _listeningQuery
                  ? 'Listening... speak your question'
                  : 'e.g., "What are my upcoming deadlines?"',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: IconButton(
                tooltip: _listeningQuery ? 'Stop voice input' : 'Ask by voice',
                icon: Icon(
                  _listeningQuery ? Icons.stop_rounded : Icons.mic_rounded,
                  color: _listeningQuery ? AppColors.coral : AppColors.cyan,
                ),
                onPressed: _toggleAskMic,
              ),
            ),
            onSubmitted: (_) => _runQuery(),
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
                  onPressed: () => _runQuery(p),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => _runQuery(),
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
  String? _imagePath;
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
        _imagePath = f.path;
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
                          _imagePath = null;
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
                        initialReceiptPath: _imagePath,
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
                        initialReceiptPath: _imagePath,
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
