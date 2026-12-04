import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/config/app_config.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/glass_card.dart';
import '../../data/repositories/app_repositories.dart';
import '../../data/storage/app_database.dart';
import '../../domain/academic/academic_engines.dart';
import '../../domain/ai/ai_engine.dart';
import '../../domain/models/app_models.dart';
import '../../services/ai/ai_providers.dart';
import '../../services/documents/document_text_extractor.dart';

const _uuid = Uuid();

/// #34 ExamReady & #41 Learning Library.
class LearningLibraryScreen extends ConsumerWidget {
  const LearningLibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(quickNotesProvider);
    final cards = ref.watch(flashcardsProvider);
    final schedules = ref.watch(schedulesProvider);
    final exams = schedules.where((s) => s.kind == 'exam').toList();

    return Scaffold(
      appBar: AppBar(title: const Text('ExamReady & Learning Library')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ExamReady Coverage & Plan (${exams.length} scheduled exams)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (exams.isEmpty)
                  const Text(
                    'Add exam blocks in SmartCalendar (type: Exam) to build daily review plans.',
                  )
                else
                  for (final ex in exams)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.quiz_rounded,
                        color: AppColors.amber,
                      ),
                      title: Text(ex.title),
                      subtitle: Text(
                        'Coverage review: 30m flashcards + 15m practice quiz',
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
                  'Library Overview',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Text('Quick Notes saved: ${notes.length}'),
                Text('Flashcards in MemoryBoost: ${cards.length}'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// #35 Reviewer Maker, #36 Quiz Generator, and #38 Quiz Analytics.
class ReviewerMakerScreen extends ConsumerStatefulWidget {
  const ReviewerMakerScreen({super.key});

  @override
  ConsumerState<ReviewerMakerScreen> createState() =>
      _ReviewerMakerScreenState();
}

class _ReviewerMakerScreenState extends ConsumerState<ReviewerMakerScreen> {
  final _titleCtrl = TextEditingController();
  final _sourceCtrl = TextEditingController();
  String _difficulty = 'medium';
  String _language = 'en';
  List<String> _summaryPoints = [];
  List<Map<String, String>> _flashcards = [];
  List<Map<String, dynamic>> _questions = [];
  String _groundingLabel = '';
  bool _generating = false;
  bool _importingFile = false;
  String? _importedFileLabel;
  CancellationToken? _cancelToken;
  int _correctCount = 0;
  int _answeredCount = 0;

  Future<void> _importStudyFile() async {
    setState(() => _importingFile = true);
    try {
      final picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: DocumentTextExtractor.supportedExtensions,
        withData: true,
      );
      if (picked == null || picked.files.isEmpty) return;

      final file = picked.files.first;
      final bytes = file.bytes;
      if (bytes == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not read bytes from the selected file.'),
          ),
        );
        return;
      }

      final result = DocumentTextExtractor.extract(
        fileName: file.name,
        bytes: bytes,
      );
      if (!mounted) return;

      if (!result.ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.errorMessage ?? 'File import failed.')),
        );
        return;
      }

      setState(() {
        _sourceCtrl.text = result.text;
        if (_titleCtrl.text.trim().isEmpty) {
          _titleCtrl.text = DocumentTextExtractor.suggestedTitleFromFileName(
            file.name,
          );
        }
        _importedFileLabel =
            '${file.name} (${result.sourceFormat} · ${result.charCount} chars)';
      });

      final cloudNote = result.charCount > 11500
          ? ' Cloud AI will process the first 11,500 chars.'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported ${result.charCount} chars from ${file.name}.$cloudNote',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _importingFile = false);
      }
    }
  }

  Future<bool> _checkOnline() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }

  Future<void> _generateExtractiveReviewer() async {
    final text = _sourceCtrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Paste or import study text first.')),
      );
      return;
    }
    final token = CancellationToken();
    setState(() {
      _generating = true;
      _cancelToken = token;
    });

    final prefs = ref.read(preferencesProvider);
    final isOnline = await _checkOnline();
    final destinationId =
        (AppConfig.isAiGatewayConfigured && prefs.aiCloudConsent)
        ? prefs.preferredCloudAiProvider
        : null;

    final res = await ref
        .read(aiRouterProvider)
        .route(
          request: AiRequest(
            requestId: _uuid.v4(),
            accountId: 'guest',
            taskKind: AiTaskKind.reviewerSummary,
            sourceText: text,
            language: _language,
            difficulty: _difficulty,
          ),
          mode: prefs.aiMode,
          isOnline: isOnline,
          authorizedCloudDestinationId: destinationId,
          cancelToken: token,
        );

    if (!mounted) return;
    setState(() {
      _generating = false;
      _cancelToken = null;
      if (res.ok) {
        _summaryPoints = res.summaryPoints;
        _flashcards = res.flashcards;
        _questions = res.questions;
        _groundingLabel = res.groundingLabel;
        _correctCount = 0;
        _answeredCount = 0;
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res.errorMessage ?? 'Generation failed.')),
        );
      }
    });
  }

  Future<void> _saveFlashcardsToDeck() async {
    if (_flashcards.isEmpty) return;
    final deck = _titleCtrl.text.trim().isEmpty
        ? 'Reviewer Deck'
        : _titleCtrl.text.trim();
    final now = DateTime.now().toUtc();
    for (final fc in _flashcards) {
      await ref
          .read(flashcardsProvider.notifier)
          .upsert(
            FlashcardModel(
              id: _uuid.v4(),
              deckTitle: deck,
              front: fc['front'] ?? '',
              back: fc['back'] ?? '',
              nextReviewAt: now,
            ),
          );
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added ${_flashcards.length} flashcard(s) to MemoryBoost!',
          ),
        ),
      );
    }
  }

  Future<void> _saveReviewer() async {
    if (_summaryPoints.isEmpty) return;
    final id = _uuid.v4();
    await ref.read(appDatabaseProvider).putRecord(StorageStores.reviewers, id, {
      'id': id,
      'title': _titleCtrl.text.trim().isEmpty
          ? 'Study Reviewer'
          : _titleCtrl.text.trim(),
      'points': _summaryPoints,
      'questions': _questions,
      'difficulty': _difficulty,
      'language': _language,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    }, searchText: '${_titleCtrl.text} ${_summaryPoints.join(' ')}');
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Reviewer saved locally.')));
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _sourceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesProvider);
    final usingCloud =
        AppConfig.isAiGatewayConfigured &&
        prefs.aiCloudConsent &&
        prefs.aiMode != AiOperationMode.offlineOnly;

    return Scaffold(
      appBar: AppBar(title: const Text('Reviewer Maker & Quiz')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GlassCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Chip(
                  avatar: Icon(
                    usingCloud
                        ? Icons.cloud_done_rounded
                        : Icons.offline_bolt_rounded,
                    size: 16,
                  ),
                  label: Text(
                    usingCloud
                        ? 'Free Cloud AI Gateway (${prefs.preferredCloudAiProvider.toUpperCase()}) · Offline Fallback'
                        : 'Built-in Extractive / Template Mode (Zero-Cost)',
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: (_generating || _importingFile)
                          ? null
                          : _importStudyFile,
                      icon: const Icon(Icons.upload_file_rounded),
                      label: Text(
                        _importingFile ? 'Importing...' : 'Import PDF / File',
                      ),
                    ),
                    if (_sourceCtrl.text.isNotEmpty ||
                        _importedFileLabel != null)
                      TextButton(
                        onPressed: _generating
                            ? null
                            : () => setState(() {
                                _sourceCtrl.clear();
                                _importedFileLabel = null;
                              }),
                        child: const Text('Clear'),
                      ),
                    if (_importedFileLabel != null)
                      Chip(
                        avatar: const Icon(Icons.description_rounded, size: 16),
                        label: Text(_importedFileLabel!),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Reviewer Title',
                    hintText: 'e.g., Biology Chapter 4 Reviewer',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _sourceCtrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Source Notes / Extracted OCR Text',
                    hintText: 'Paste lecture notes or definitions (sentences become grounded flashcards & quiz items)...',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _difficulty,
                        decoration: const InputDecoration(
                          labelText: 'Difficulty',
                        ),
                        items: const [
                          DropdownMenuItem(value: 'easy', child: Text('Easy')),
                          DropdownMenuItem(
                            value: 'medium',
                            child: Text('Medium'),
                          ),
                          DropdownMenuItem(value: 'hard', child: Text('Hard')),
                        ],
                        onChanged: (v) =>
                            setState(() => _difficulty = v ?? 'medium'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _language,
                        decoration: const InputDecoration(
                          labelText: 'Language',
                        ),
                        items: const [
                          DropdownMenuItem(value: 'en', child: Text('English')),
                          DropdownMenuItem(
                            value: 'fil',
                            child: Text('Filipino / Taglish'),
                          ),
                        ],
                        onChanged: (v) => setState(() => _language = v ?? 'en'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _generating
                          ? null
                          : _generateExtractiveReviewer,
                      icon: const Icon(Icons.auto_fix_high_rounded),
                      label: Text(
                        _generating
                            ? 'Generating...'
                            : 'Generate Reviewer & Quiz',
                      ),
                    ),
                    if (_generating)
                      TextButton(
                        onPressed: () => _cancelToken?.cancel(),
                        child: const Text('Cancel'),
                      ),
                    if (_summaryPoints.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: _saveReviewer,
                        icon: const Icon(Icons.save_rounded),
                        label: const Text('Save Locally'),
                      ),
                    if (_flashcards.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: _saveFlashcardsToDeck,
                        icon: const Icon(Icons.style_rounded),
                        label: Text('Save ${_flashcards.length} Cards'),
                      ),
                  ],
                ),
                if (_groundingLabel.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _groundingLabel,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
          if (_summaryPoints.isNotEmpty) ...[
            const SizedBox(height: 12),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Source-Grounded Key Points (${_summaryPoints.length})',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  for (final p in _summaryPoints)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• $p'),
                    ),
                ],
              ),
            ),
          ],
          if (_questions.isNotEmpty) ...[
            const SizedBox(height: 12),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Practice Quiz (Score: $_correctCount/$_answeredCount)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  for (final q in _questions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '[${q['type']}] ${q['prompt']}',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Answer: ${q['answer']} · ${q['explanation']}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              OutlinedButton(
                                onPressed: () => setState(() {
                                  _answeredCount++;
                                  _correctCount++;
                                }),
                                child: const Text('Got it right'),
                              ),
                              const SizedBox(width: 8),
                              TextButton(
                                onPressed: () =>
                                    setState(() => _answeredCount++),
                                child: const Text('Needs review'),
                              ),
                            ],
                          ),
                        ],
                      ),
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

/// #37 MemoryBoost — SM-2 spaced repetition flashcards.
class FlashcardsScreen extends ConsumerStatefulWidget {
  const FlashcardsScreen({super.key});

  @override
  ConsumerState<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends ConsumerState<FlashcardsScreen> {
  bool _showBack = false;

  Future<void> _addCard() async {
    final deckCtrl = TextEditingController(text: 'General');
    final frontCtrl = TextEditingController();
    final backCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Flashcard'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: deckCtrl,
              decoration: const InputDecoration(labelText: 'Deck'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: frontCtrl,
              decoration: const InputDecoration(
                labelText: 'Question / Front *',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: backCtrl,
              decoration: const InputDecoration(labelText: 'Answer / Back *'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (frontCtrl.text.trim().isEmpty ||
                  backCtrl.text.trim().isEmpty) {
                return;
              }
              Navigator.of(ctx).pop(true);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (ok == true && mounted) {
      await ref
          .read(flashcardsProvider.notifier)
          .upsert(
            FlashcardModel(
              id: _uuid.v4(),
              deckTitle: deckCtrl.text.trim().isEmpty
                  ? 'General'
                  : deckCtrl.text.trim(),
              front: frontCtrl.text.trim(),
              back: backCtrl.text.trim(),
              nextReviewAt: DateTime.now().toUtc(),
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cards = ref.watch(flashcardsProvider);
    final now = DateTime.now().toUtc();
    final due = cards.where((c) => !c.nextReviewAt.isAfter(now)).toList();
    final current = due.isNotEmpty ? due.first : null;

    return Scaffold(
      appBar: AppBar(title: const Text('MemoryBoost (SM-2)')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addCard,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Card'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (current == null)
            GlassCard(
              child: Text(
                cards.isEmpty
                    ? 'No flashcards yet. Tap "Add Card" to start a deck.'
                    : 'All ${cards.length} card(s) reviewed! Come back when the next interval is due.',
              ),
            )
          else
            GlassCard(
              onTap: () => setState(() => _showBack = !_showBack),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Deck: ${current.deckTitle} (${due.length} due)',
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _showBack ? current.back : current.front,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _showBack
                        ? 'Rate recall quality (SM-2):'
                        : 'Tap card to reveal answer',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (_showBack) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final q in [
                          (0, 'Again'),
                          (3, 'Hard'),
                          (4, 'Good'),
                          (5, 'Easy'),
                        ])
                          FilledButton.tonal(
                            onPressed: () async {
                              final next = Sm2FlashcardEngine.review(
                                current,
                                q.$1,
                              );
                              await ref
                                  .read(flashcardsProvider.notifier)
                                  .upsert(next);
                              setState(() => _showBack = false);
                            },
                            child: Text(q.$2),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 16),
          for (final c in cards)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(c.front),
                  subtitle: Text(
                    'Interval: ${c.intervalDays}d · Next: ${AppStrings.formatDate(c.nextReviewAt)}',
                  ),
                  trailing: IconButton(
                    tooltip: 'Delete flashcard',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () =>
                        ref.read(flashcardsProvider.notifier).remove(c.id),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// #39 GradeTrack & #40 SmartGrade Simulator.
class GradesScreen extends ConsumerStatefulWidget {
  const GradesScreen({super.key});

  @override
  ConsumerState<GradesScreen> createState() => _GradesScreenState();
}

class _GradesScreenState extends ConsumerState<GradesScreen> {
  double _targetFinal = 85.0;

  Future<void> _addComponent() async {
    final nameCtrl = TextEditingController();
    final weightCtrl = TextEditingController(text: '20');
    final scoreCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Grade Component'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Component Name *',
                hintText: 'e.g., Midterm Exam',
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: weightCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Weight (%) *'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: scoreCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Score (%) — leave blank if pending',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final w = double.tryParse(weightCtrl.text.trim());
              if (nameCtrl.text.trim().isEmpty ||
                  w == null ||
                  w <= 0 ||
                  w > 100) {
                return;
              }
              Navigator.of(ctx).pop(true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (ok == true && mounted) {
      final score = double.tryParse(scoreCtrl.text.trim());
      await ref
          .read(gradesProvider.notifier)
          .upsert(
            GradeComponentModel(
              id: _uuid.v4(),
              subjectId: 'default',
              name: nameCtrl.text.trim(),
              weightPercent: double.parse(weightCtrl.text.trim()),
              scorePercent: score?.clamp(0, 100),
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(gradesProvider);
    final summary = GradeCalculator.compute(items);
    final required = GradeCalculator.requiredRemainingScore(
      items: items,
      targetFinalPercent: _targetFinal,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('GradeTrack & Simulator')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addComponent,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Component'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          GlassCard(
            borderColor: summary.isWeightValid
                ? AppColors.emerald
                : AppColors.amber,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Unofficial Grade Summary',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Total Weight Configured: ${summary.totalWeightPercent.toStringAsFixed(1)}% ${summary.isWeightValid ? "(Valid 100%)" : "(Should equal 100%)"}',
                ),
                Text(
                  summary.currentAveragePercent == null
                      ? 'Current Weighted Average: No scores entered yet'
                      : 'Current Graded Average: ${summary.currentAveragePercent!.toStringAsFixed(2)}%',
                ),
                const Divider(height: 20),
                Text(
                  'SmartGrade Simulator (Target: ${_targetFinal.toStringAsFixed(0)}%)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Slider(
                  min: 60,
                  max: 100,
                  divisions: 40,
                  value: _targetFinal,
                  label: '${_targetFinal.toStringAsFixed(0)}%',
                  onChanged: (v) => setState(() => _targetFinal = v),
                ),
                Text(
                  required == null
                      ? 'All 100% of weights are already graded.'
                      : 'Formula: (${_targetFinal.toStringAsFixed(1)} - ${summary.earnedWeightedPoints.toStringAsFixed(2)}) / ${(100 - summary.scoredWeightPercent).toStringAsFixed(1)}% = ${required.toStringAsFixed(2)}% needed on remaining work.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final g in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(g.name),
                  subtitle: Text(
                    'Weight: ${g.weightPercent.toStringAsFixed(1)}% · Score: ${g.scorePercent?.toStringAsFixed(1) ?? "Pending"}%',
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove grade item',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () =>
                        ref.read(gradesProvider.notifier).remove(g.id),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
