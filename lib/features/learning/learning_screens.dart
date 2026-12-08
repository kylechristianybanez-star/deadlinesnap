import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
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
class LearningLibraryScreen extends ConsumerStatefulWidget {
  const LearningLibraryScreen({super.key});

  @override
  ConsumerState<LearningLibraryScreen> createState() =>
      _LearningLibraryScreenState();
}

class _LearningLibraryScreenState extends ConsumerState<LearningLibraryScreen> {
  List<Map<String, dynamic>> _savedReviewers = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadReviewers();
  }

  Future<void> _loadReviewers() async {
    final rows = await ref
        .read(appDatabaseProvider)
        .listRecords(StorageStores.reviewers);
    rows.sort((a, b) {
      final sa = (a['createdAt'] as String?) ?? '';
      final sb = (b['createdAt'] as String?) ?? '';
      return sb.compareTo(sa);
    });
    if (!mounted) return;
    setState(() {
      _savedReviewers = rows;
      _loading = false;
    });
  }

  Future<void> _deleteReviewer(String id, String title) async {
    final ok = await showConfirmDeleteDialog(
      context,
      title: 'Delete Reviewer?',
      message: 'Remove "$title" from Learning Library?',
    );
    if (!ok) return;
    await ref
        .read(appDatabaseProvider)
        .deleteRecord(StorageStores.reviewers, id);
    await _loadReviewers();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(dataEpochProvider, (_, _) => _loadReviewers());
    final notes = ref.watch(quickNotesProvider);
    final cards = ref.watch(flashcardsProvider);
    final schedules = ref.watch(schedulesProvider);
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final nowMin = now.hour * 60 + now.minute;
    final exams = schedules.where((s) {
      if (s.kind != 'exam' && s.kind != 'quiz') return false;
      if (s.specificDate != null) {
        final sd = s.specificDate!.toLocal();
        final sdDay = DateTime(sd.year, sd.month, sd.day);
        if (sdDay.isBefore(todayStart)) return false;
        if (sdDay.year == todayStart.year &&
            sdDay.month == todayStart.month &&
            sdDay.day == todayStart.day &&
            s.endMinutes <= nowMin) {
          return false;
        }
      }
      return true;
    }).toList()
      ..sort((a, b) {
        if (a.specificDate != null && b.specificDate != null) {
          return a.specificDate!.compareTo(b.specificDate!);
        }
        return a.specificDate != null ? -1 : (b.specificDate != null ? 1 : 0);
      });

    return Scaffold(
      appBar: AppBar(title: const Text('ExamReady & Learning Library')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/academic/reviewer');
          await _loadReviewers();
        },
        icon: const Icon(Icons.auto_fix_high_rounded),
        label: const Text('New Reviewer'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'STUDY VAULT & EXAM COVERAGE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.cyan,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Saved Reviewers, Exam Plans & Decks',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Reviewers',
                        value: '${_savedReviewers.length}',
                        icon: Icons.auto_stories_rounded,
                        accent: AppColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Flashcards',
                        value: '${cards.length}',
                        icon: Icons.style_rounded,
                        accent: AppColors.violet,
                        onTap: () => context.push('/academic/flashcards'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Notes',
                        value: '${notes.length}',
                        icon: Icons.sticky_note_2_rounded,
                        accent: AppColors.emerald,
                        onTap: () => context.push('/academic/notes'),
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
                    const Icon(
                      Icons.auto_stories_rounded,
                      color: AppColors.cyan,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Saved Reviewers & Quizzes (${_savedReviewers.length})',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_savedReviewers.isEmpty)
                  const Text(
                    'No saved reviewers yet. Tap "New Reviewer" to build one from PDFs or notes.',
                  )
                else
                  for (final r in _savedReviewers) ...[
                    Builder(
                      builder: (context) {
                        final id = (r['id'] as String?) ?? '';
                        final title = (r['title'] as String?) ?? 'Study Reviewer';
                        final pts = (r['points'] as List?)?.length ?? 0;
                        final qs = (r['questions'] as List?)?.length ?? 0;
                        final createdAt = DateTime.tryParse(
                          (r['createdAt'] as String?) ?? '',
                        );
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(
                            Icons.description_rounded,
                            color: AppColors.cyan,
                          ),
                          title: Text(title),
                          subtitle: Text(
                            '$pts key points · $qs quiz items'
                            '${createdAt != null ? ' · ${AppStrings.formatDate(createdAt)}' : ''}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Open / Retake',
                                icon: const Icon(
                                  Icons.play_circle_outline_rounded,
                                  color: AppColors.emerald,
                                ),
                                onPressed: () async {
                                  await context.push(
                                    '/academic/reviewer',
                                    extra: {'savedReviewer': r},
                                  );
                                  await _loadReviewers();
                                },
                              ),
                              IconButton(
                                tooltip: 'Delete reviewer',
                                icon: const Icon(Icons.delete_outline_rounded),
                                onPressed: id.isEmpty
                                    ? null
                                    : () => _deleteReviewer(id, title),
                              ),
                            ],
                          ),
                          onTap: () async {
                            await context.push(
                              '/academic/reviewer',
                              extra: {'savedReviewer': r},
                            );
                            await _loadReviewers();
                          },
                        );
                      },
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
                Text(
                  'ExamReady Coverage & Plan (${exams.length} upcoming)',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (exams.isEmpty)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Add exam or quiz blocks in SmartCalendar to build daily review plans.',
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => context.push('/academic/schedule'),
                        icon: const Icon(Icons.calendar_month_rounded),
                        label: const Text('Open SmartCalendar'),
                      ),
                    ],
                  )
                else
                  for (final ex in exams)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        ex.kind == 'quiz'
                            ? Icons.quiz_rounded
                            : Icons.fact_check_rounded,
                        color: ex.kind == 'quiz'
                            ? AppColors.amber
                            : AppColors.coral,
                      ),
                      title: Text('${ex.kind.toUpperCase()}: ${ex.title}'),
                      subtitle: Text(
                        '${ex.specificDate != null ? '${AppStrings.formatDate(ex.specificDate!)} · ' : ''}Coverage review: 30m flashcards + 15m practice quiz',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push('/academic/schedule'),
                    ),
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
  const ReviewerMakerScreen({
    super.key,
    this.initialTitle,
    this.initialSourceText,
    this.savedReviewer,
  });

  final String? initialTitle;
  final String? initialSourceText;
  final Map<String, dynamic>? savedReviewer;

  @override
  ConsumerState<ReviewerMakerScreen> createState() =>
      _ReviewerMakerScreenState();
}

class _ReviewerMakerScreenState extends ConsumerState<ReviewerMakerScreen> {
  final _titleCtrl = TextEditingController();
  final _sourceCtrl = TextEditingController();
  final _countCtrl = TextEditingController(text: '10');
  final _scrollCtrl = ScrollController();
  String? _savedId;

  @override
  void initState() {
    super.initState();
    final saved = widget.savedReviewer;
    if (saved != null) {
      _savedId = saved['id'] as String?;
      _titleCtrl.text = (saved['title'] as String?) ?? '';
      final savedSource = (saved['sourceText'] as String?) ?? '';
      if (savedSource.isNotEmpty) {
        _sourceCtrl.text = savedSource;
      }
      _difficulty = (saved['difficulty'] as String?) ?? 'medium';
      _language = (saved['language'] as String?) ?? 'en';
      final pts = (saved['points'] as List?) ?? const [];
      _summaryPoints = pts.map((e) => '$e').toList();
      final qs = (saved['questions'] as List?) ?? const [];
      _questions = qs
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      _allQuestions = List<Map<String, dynamic>>.from(_questions);
      final fcs = (saved['flashcards'] as List?) ?? const [];
      _flashcards = fcs
          .whereType<Map>()
          .map(
            (e) => {
              'front': '${e['front'] ?? ''}',
              'back': '${e['back'] ?? ''}',
            },
          )
          .toList();
      _groundingLabel = 'Loaded saved reviewer';
      if (_summaryPoints.isNotEmpty || _questions.isNotEmpty) {
        _setupExpanded = false;
      }
    } else {
      if (widget.initialTitle != null && widget.initialTitle!.isNotEmpty) {
        _titleCtrl.text = widget.initialTitle!;
      }
      if (widget.initialSourceText != null &&
          widget.initialSourceText!.isNotEmpty) {
        _sourceCtrl.text = widget.initialSourceText!;
      }
    }
  }
  String _difficulty = 'medium';
  String _language = 'en';
  String _outputMode = 'reviewer_and_quiz';
  String _codeLanguage = 'auto';
  bool _instantCheck = true;
  bool _autoGenerateOnImport = true;
  bool _setupExpanded = true;
  int _questionCount = 10;
  Set<String> _selectedTypes = {
    'multiple_choice',
    'identification',
    'fill_in_the_blank',
    'true_false',
    'enumeration',
    'code_quiz',
  };

  List<String> _summaryPoints = [];
  List<Map<String, String>> _flashcards = [];
  List<Map<String, dynamic>> _questions = [];
  List<Map<String, dynamic>> _allQuestions = [];
  String _groundingLabel = '';
  String _progressLabel = '';
  bool _generating = false;
  bool _importingFile = false;
  String? _importedFileLabel;
  CancellationToken? _cancelToken;

  final Map<int, String> _selectedChoice = {};
  final Map<int, TextEditingController> _typedControllers = {};
  final Map<int, bool> _checked = {};
  final Map<int, bool> _isCorrect = {};
  bool _examSubmitted = false;

  static const _typeLabels = <String, String>{
    'multiple_choice': 'Multiple Choice',
    'identification': 'Identification',
    'fill_in_the_blank': 'Fill in the Blank',
    'true_false': 'True / False',
    'enumeration': 'Enumeration',
    'code_quiz': 'Code Quiz',
  };

  static const _codeLanguages = [
    'auto',
    'Python',
    'Java',
    'JavaScript',
    'C#',
    'C++',
    'SQL',
    'PHP',
    'Dart',
    'HTML/CSS',
  ];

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
        _savedId = null;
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
      if (_autoGenerateOnImport) {
        if (mounted) setState(() => _importingFile = false);
        await _generateExtractiveReviewer();
      }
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

  void _resetQuizState() {
    for (final c in _typedControllers.values) {
      c.dispose();
    }
    _typedControllers.clear();
    _selectedChoice.clear();
    _checked.clear();
    _isCorrect.clear();
    _examSubmitted = false;
  }

  TextEditingController _controllerFor(int index) {
    return _typedControllers.putIfAbsent(index, TextEditingController.new);
  }

  void _setQuestionCount(int value) {
    final clamped = value.clamp(1, 50);
    setState(() {
      _questionCount = clamped;
      _countCtrl.text = '$clamped';
    });
  }

  String _normalizeAnswer(String s) {
    return s
        .toLowerCase()
        .replaceAll(RegExp(r'[`".,:;!?()]+'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  bool _gradeAnswer(Map<String, dynamic> q, String userAnswer) {
    final expectedRaw = (q['answer'] ?? '').toString().trim();
    final userNorm = _normalizeAnswer(userAnswer);
    final expNorm = _normalizeAnswer(expectedRaw);
    if (userNorm.isEmpty || expNorm.isEmpty) return false;
    if (userNorm == expNorm) return true;

    final options =
        (q['options'] as List?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];
    if (options.isNotEmpty) {
      final letterMatch = RegExp(r'^([a-z])[\).]?$').firstMatch(expNorm);
      if (letterMatch != null) {
        final idx = letterMatch.group(1)!.codeUnitAt(0) - 97;
        if (idx >= 0 &&
            idx < options.length &&
            userNorm == _normalizeAnswer(options[idx])) {
          return true;
        }
      }
      final userLetterMatch = RegExp(r'^([a-z])[\).]?$').firstMatch(userNorm);
      if (userLetterMatch != null) {
        final idx = userLetterMatch.group(1)!.codeUnitAt(0) - 97;
        if (idx >= 0 &&
            idx < options.length &&
            expNorm == _normalizeAnswer(options[idx])) {
          return true;
        }
      }
    }

    final typeStr = (q['type'] ?? '').toString().toLowerCase();
    if (typeStr.contains('enum')) {
      final expectedParts = expectedRaw
          .split(RegExp(r'[,;\n]+'))
          .map(_normalizeAnswer)
          .where((p) => p.isNotEmpty)
          .toList();
      if (expectedParts.isEmpty) return false;
      final hits = expectedParts.where((p) => userNorm.contains(p)).length;
      return hits >= (expectedParts.length / 2).ceil();
    }
    return false;
  }

  void _checkTypedQuestion(int index) {
    if (index < 0 || index >= _questions.length) return;
    final answer = _controllerFor(index).text;
    if (answer.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Type your answer first or tap Reveal.')),
      );
      return;
    }
    final ok = _gradeAnswer(_questions[index], answer);
    setState(() {
      _checked[index] = true;
      _isCorrect[index] = ok;
    });
  }

  void _revealTypedQuestion(int index) {
    if (index < 0 || index >= _questions.length) return;
    final answer = _controllerFor(index).text;
    final ok = answer.trim().isNotEmpty && _gradeAnswer(_questions[index], answer);
    setState(() {
      _checked[index] = true;
      _isCorrect[index] = ok;
    });
  }

  void _submitExam() {
    setState(() {
      _examSubmitted = true;
      for (int i = 0; i < _questions.length; i++) {
        final q = _questions[i];
        final opts =
            (q['options'] as List?)
                ?.map((e) => e.toString())
                .where((e) => e.trim().isNotEmpty)
                .toList() ??
            const <String>[];
        final userAns = opts.isNotEmpty
            ? (_selectedChoice[i] ?? '')
            : _controllerFor(i).text;
        _checked[i] = true;
        _isCorrect[i] =
            userAns.trim().isNotEmpty && _gradeAnswer(q, userAns);
      }
    });
  }

  void _retryMissedOnly() {
    final missed = <Map<String, dynamic>>[];
    for (int i = 0; i < _questions.length; i++) {
      if (_isCorrect[i] != true) {
        missed.add(_questions[i]);
      }
    }
    if (missed.isEmpty) return;
    setState(() {
      _questions = missed;
      _resetQuizState();
    });
  }

  void _retryAllQuestions() {
    if (_allQuestions.isEmpty) return;
    setState(() {
      _questions = List<Map<String, dynamic>>.from(_allQuestions);
      _resetQuizState();
    });
  }

  String _buildPrintableSummaryText() {
    final buf = StringBuffer();
    final title = _titleCtrl.text.trim().isEmpty
        ? 'Study Reviewer'
        : _titleCtrl.text.trim();
    buf.writeln(title);
    buf.writeln('=' * title.length);
    if (_summaryPoints.isNotEmpty) {
      buf.writeln('\nKEY POINTS:');
      for (final p in _summaryPoints) {
        buf.writeln('• $p');
      }
    }
    if (_questions.isNotEmpty) {
      buf.writeln('\nQUIZ ITEMS (${_questions.length}):');
      for (int i = 0; i < _questions.length; i++) {
        final q = _questions[i];
        buf.writeln('${i + 1}. ${q['prompt'] ?? ''}');
        final opts = (q['options'] as List?) ?? const [];
        for (int oi = 0; oi < opts.length; oi++) {
          buf.writeln('   ${String.fromCharCode(65 + oi)}) ${opts[oi]}');
        }
        buf.writeln('   Answer: ${q['answer'] ?? ''}');
      }
    }
    return buf.toString();
  }

  Future<void> _exportReviewerPdf() async {
    if (_summaryPoints.isEmpty && _questions.isEmpty) return;
    final doc = pw.Document();
    final title = _titleCtrl.text.trim().isEmpty
        ? 'Study Reviewer'
        : _titleCtrl.text.trim();
    doc.addPage(
      pw.MultiPage(
        build: (_) => [
          pw.Text(
            title,
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 10),
          if (_summaryPoints.isNotEmpty) ...[
            pw.Text(
              'Key Points',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            for (final p in _summaryPoints) pw.Bullet(text: p),
            pw.SizedBox(height: 10),
          ],
          if (_questions.isNotEmpty) ...[
            pw.Text(
              'Practice Quiz (${_questions.length})',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            for (int i = 0; i < _questions.length; i++) ...[
              pw.SizedBox(height: 6),
              pw.Text('${i + 1}. ${_questions[i]['prompt'] ?? ''}'),
              if ((_questions[i]['codeSnippet'] ?? '')
                  .toString()
                  .trim()
                  .isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(vertical: 4),
                  child: pw.Text(
                    (_questions[i]['codeSnippet'] ?? '').toString(),
                    style: pw.TextStyle(font: pw.Font.courier(), fontSize: 9.5),
                  ),
                ),
              for (
                int oi = 0;
                oi < ((_questions[i]['options'] as List?) ?? const []).length;
                oi++
              )
                pw.Text(
                  '   ${String.fromCharCode(65 + oi)}) ${((_questions[i]['options'] as List?) ?? const [])[oi]}',
                ),
              pw.Text('Answer: ${_questions[i]['answer'] ?? ''}'),
            ],
          ],
        ],
      ),
    );
    final bytes = await doc.save();
    await Printing.layoutPdf(
      name: '${title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  Future<void> _generateExtractiveReviewer() async {
    final text = _sourceCtrl.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Paste or import study text first.')),
      );
      return;
    }

    final parsedCount = int.tryParse(_countCtrl.text.trim()) ?? _questionCount;
    final desiredCount = _outputMode == 'reviewer_only'
        ? 0
        : parsedCount.clamp(1, 50);
    _questionCount = desiredCount == 0 ? _questionCount : desiredCount;

    final token = CancellationToken();
    setState(() {
      _generating = true;
      _progressLabel = 'Preparing generator...';
      _cancelToken = token;
    });

    final prefs = ref.read(preferencesProvider);
    final isOnline = await _checkOnline();
    final destinationId =
        (AppConfig.isAiGatewayConfigured && prefs.aiCloudConsent)
        ? prefs.preferredCloudAiProvider
        : null;
    final typesList = _selectedTypes.length == _typeLabels.length
        ? const <String>[]
        : _selectedTypes.toList();

    final collectedPoints = <String>[];
    final collectedCards = <Map<String, String>>[];
    final collectedQuestions = <Map<String, dynamic>>[];
    final seenPrompts = <String>{};
    var finalLabel = '';

    final totalNeeded = _outputMode == 'reviewer_only' ? 0 : desiredCount;
    final batches = totalNeeded <= 20
        ? [totalNeeded]
        : <int>[
            for (int rem = totalNeeded; rem > 0; rem -= 20)
              rem > 20 ? 20 : rem,
          ];

    for (int b = 0; b < batches.length; b++) {
      if (token.isCancelled || !mounted) break;
      final batchCount = batches[b];
      if (mounted) {
        setState(() {
          _progressLabel = batches.length > 1
              ? 'Generating batch ${b + 1} of ${batches.length} (${collectedQuestions.length}/$totalNeeded items)...'
              : 'Generating $_outputMode content...';
        });
      }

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
              outputLength: _questionCount >= 15 ? 'detailed' : 'medium',
              questionCount: batchCount == 0 ? 1 : batchCount,
              questionTypes: typesList,
              outputMode: b == 0 ? _outputMode : 'quiz_only',
              codeLanguage: _codeLanguage,
              batchOffset: b,
            ),
            mode: prefs.aiMode,
            isOnline: isOnline,
            authorizedCloudDestinationId: destinationId,
            cancelToken: token,
          );

      if (!res.ok) {
        if (b == 0) {
          if (!mounted) return;
          setState(() {
            _generating = false;
            _progressLabel = '';
            _cancelToken = null;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(res.errorMessage ?? 'Generation failed.')),
          );
          return;
        }
        break;
      }

      finalLabel = res.groundingLabel;
      if (b == 0) {
        collectedPoints.addAll(res.summaryPoints);
        collectedCards.addAll(res.flashcards);
      }
      for (final q in res.questions) {
        final promptKey = (q['prompt'] ?? '').toString().trim().toLowerCase();
        if (promptKey.isNotEmpty && seenPrompts.add(promptKey)) {
          collectedQuestions.add(q);
        }
      }
    }

    if (!mounted) return;
    final hasResults =
        collectedPoints.isNotEmpty || collectedQuestions.isNotEmpty;
    setState(() {
      _generating = false;
      _progressLabel = '';
      _cancelToken = null;
      _summaryPoints = collectedPoints;
      _flashcards = collectedCards;
      _questions = _outputMode == 'reviewer_only' ? [] : collectedQuestions;
      _allQuestions = List<Map<String, dynamic>>.from(_questions);
      _groundingLabel = finalLabel;
      if (hasResults) {
        _setupExpanded = false;
      }
      _resetQuizState();
    });
    if (hasResults && _scrollCtrl.hasClients) {
      await _scrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _saveFlashcardsToDeck() async {
    if (_flashcards.isEmpty) return;
    final deck = _titleCtrl.text.trim().isEmpty
        ? 'Reviewer Deck'
        : _titleCtrl.text.trim();
    final existingFronts = {
      for (final c in ref.read(flashcardsProvider))
        if (c.deckTitle == deck) c.front.trim().toLowerCase(),
    };
    final now = DateTime.now().toUtc();
    int added = 0;
    for (final fc in _flashcards) {
      final front = (fc['front'] ?? '').trim();
      final back = (fc['back'] ?? '').trim();
      if (front.isEmpty || back.isEmpty) continue;
      if (!existingFronts.add(front.toLowerCase())) continue;
      await ref
          .read(flashcardsProvider.notifier)
          .upsert(
            FlashcardModel(
              id: _uuid.v4(),
              deckTitle: deck,
              front: front,
              back: back,
              nextReviewAt: now,
            ),
          );
      added++;
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added > 0
                ? 'Added $added new flashcard(s) to MemoryBoost!'
                : 'All flashcards from this reviewer are already in "$deck".',
          ),
        ),
      );
    }
  }

  Future<void> _saveReviewer() async {
    if (_summaryPoints.isEmpty && _questions.isEmpty && _allQuestions.isEmpty) {
      return;
    }
    final id = _savedId ?? _uuid.v4();
    _savedId = id;
    final questionsToSave =
        _allQuestions.isNotEmpty ? _allQuestions : _questions;
    await ref.read(appDatabaseProvider).putRecord(StorageStores.reviewers, id, {
      'id': id,
      'title': _titleCtrl.text.trim().isEmpty
          ? 'Study Reviewer'
          : _titleCtrl.text.trim(),
      'points': _summaryPoints,
      'questions': questionsToSave,
      'flashcards': _flashcards,
      'sourceText': _sourceCtrl.text,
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
    _countCtrl.dispose();
    _scrollCtrl.dispose();
    _resetQuizState();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final prefs = ref.watch(preferencesProvider);
    final usingCloud =
        AppConfig.isAiGatewayConfigured &&
        prefs.aiCloudConsent &&
        prefs.aiMode != AiOperationMode.offlineOnly;
    final showCodeLang =
        _outputMode != 'reviewer_only' &&
        _selectedTypes.contains('code_quiz');
    final animate = !prefs.performanceMode;

    var gradedCount = 0;
    var correctTotal = 0;
    var readyInExamCount = 0;
    for (int i = 0; i < _questions.length; i++) {
      if (_checked[i] == true) gradedCount++;
      if (_isCorrect[i] == true) correctTotal++;
      final opts = (_questions[i]['options'] as List?) ?? const [];
      if (opts.isNotEmpty) {
        if ((_selectedChoice[i] ?? '').isNotEmpty) readyInExamCount++;
      } else if (_controllerFor(i).text.trim().isNotEmpty) {
        readyInExamCount++;
      }
    }
    final allGraded =
        _questions.isNotEmpty && gradedCount == _questions.length;
    final hasMissed = allGraded && correctTotal < _questions.length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reviewer Maker & Quiz'),
        actions: [
          IconButton(
            tooltip: 'Saved Reviewers Library',
            onPressed: () => context.push('/academic/learning'),
            icon: const Icon(Icons.auto_stories_rounded),
          ),
        ],
      ),
      body: ListView(
        controller: _scrollCtrl,
        padding: const EdgeInsets.all(16),
        children: [
          AnimatedReveal(
            index: 0,
            enabled: animate,
            child: GlassCard(
              borderColor: usingCloud
                  ? AppColors.cyan.withValues(alpha: 0.45)
                  : AppColors.violet.withValues(alpha: 0.35),
              glowColor: usingCloud ? AppColors.cyan : AppColors.violet,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  usingCloud
                                      ? Icons.cloud_done_rounded
                                      : Icons.offline_bolt_rounded,
                                  size: 18,
                                  color: usingCloud
                                      ? AppColors.cyan
                                      : AppColors.emerald,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    usingCloud
                                        ? 'Free Cloud AI: ${prefs.preferredCloudAiProvider.toUpperCase()}'
                                        : 'Built-in Extractive Engine (Zero-Cost)',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleSmall,
                                  ),
                                ),
                              ],
                            ),
                            if (AppConfig.isAiGatewayConfigured)
                              Text(
                                usingCloud
                                    ? 'Online AI active · Auto-fallback across free providers'
                                    : 'Tap switch to turn ON Free Cloud AI (5 providers)',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      if (AppConfig.isAiGatewayConfigured)
                        Switch(
                          value: usingCloud,
                          onChanged: (v) => ref
                              .read(preferencesProvider.notifier)
                              .update(
                                prefs.copyWith(
                                  aiCloudConsent: v,
                                  aiMode: v &&
                                          prefs.aiMode ==
                                              AiOperationMode.offlineOnly
                                      ? AiOperationMode.smartHybrid
                                      : prefs.aiMode,
                                ),
                              ),
                        ),
                    ],
                  ),
                  if (usingCloud) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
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
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: (_generating || _importingFile)
                            ? null
                            : _importStudyFile,
                        icon: const Icon(Icons.upload_file_rounded),
                        label: Text(
                          _importingFile ? 'Scanning...' : 'Import PDF / File',
                        ),
                      ),
                      FilterChip(
                        label: const Text('Auto-Generate on Upload'),
                        selected: _autoGenerateOnImport,
                        onSelected: (v) =>
                            setState(() => _autoGenerateOnImport = v),
                      ),
                      if (!_setupExpanded)
                        OutlinedButton.icon(
                          onPressed: () =>
                              setState(() => _setupExpanded = true),
                          icon: const Icon(Icons.tune_rounded, size: 16),
                          label: const Text('Edit Setup'),
                        ),
                      if (_sourceCtrl.text.isNotEmpty ||
                          _importedFileLabel != null)
                        TextButton.icon(
                          icon: const Icon(Icons.clear_rounded, size: 16),
                          onPressed: _generating
                              ? null
                              : () => setState(() {
                                  _savedId = null;
                                  _sourceCtrl.clear();
                                  _importedFileLabel = null;
                                  _setupExpanded = true;
                                }),
                          label: const Text('Clear'),
                        ),
                      if (_importedFileLabel != null)
                        Chip(
                          avatar: const Icon(
                            Icons.description_rounded,
                            size: 16,
                          ),
                          label: Text(_importedFileLabel!),
                        ),
                    ],
                  ),
                  AnimatedCrossFade(
                    duration: const Duration(milliseconds: 240),
                    crossFadeState: _setupExpanded
                        ? CrossFadeState.showFirst
                        : CrossFadeState.showSecond,
                    secondChild: const SizedBox.shrink(),
                    firstChild: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 10),
                        TextField(
                          controller: _titleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Reviewer / Quiz Title',
                            hintText: 'e.g., IT315 Module 6 Reviewer',
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _sourceCtrl,
                          maxLines: 5,
                          decoration: const InputDecoration(
                            labelText: 'Source Notes / Extracted File Text',
                            hintText:
                                'Upload a PDF, DOCX, PPTX, TXT or paste notes/code to generate flashcards & interactive quizzes...',
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'What to Generate',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                        const SizedBox(height: 6),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                              value: 'reviewer_and_quiz',
                              label: Text('Both'),
                              icon: Icon(Icons.auto_awesome_rounded, size: 16),
                            ),
                            ButtonSegment(
                              value: 'quiz_only',
                              label: Text('Quiz Only'),
                              icon: Icon(Icons.quiz_rounded, size: 16),
                            ),
                            ButtonSegment(
                              value: 'reviewer_only',
                              label: Text('Reviewer'),
                              icon: Icon(Icons.menu_book_rounded, size: 16),
                            ),
                          ],
                          selected: {_outputMode},
                          onSelectionChanged: (s) =>
                              setState(() => _outputMode = s.first),
                        ),
                        if (_outputMode != 'reviewer_only') ...[
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Text(
                                'Number of Quiz Items (1–50)',
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                              const Spacer(),
                              SizedBox(
                                width: 78,
                                child: TextField(
                                  controller: _countCtrl,
                                  keyboardType: TextInputType.number,
                                  textAlign: TextAlign.center,
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    contentPadding: EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 8,
                                    ),
                                  ),
                                  onChanged: (v) {
                                    final parsed = int.tryParse(v.trim());
                                    if (parsed != null &&
                                        parsed >= 1 &&
                                        parsed <= 50) {
                                      setState(() => _questionCount = parsed);
                                    }
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final preset in const [5, 10, 15, 20, 30])
                                ChoiceChip(
                                  label: Text('$preset items'),
                                  selected: _questionCount == preset,
                                  onSelected: (_) => _setQuestionCount(preset),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Question Types (Pick one, several, or All)',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              FilterChip(
                                label: const Text('All Together'),
                                selected:
                                    _selectedTypes.length == _typeLabels.length,
                                onSelected: (all) {
                                  setState(() {
                                    _selectedTypes = all
                                        ? _typeLabels.keys.toSet()
                                        : {'multiple_choice'};
                                  });
                                },
                              ),
                              for (final entry in _typeLabels.entries)
                                FilterChip(
                                  avatar: entry.key == 'code_quiz'
                                      ? const Icon(Icons.code_rounded, size: 16)
                                      : null,
                                  label: Text(entry.value),
                                  selected: _selectedTypes.contains(entry.key),
                                  onSelected: (on) {
                                    setState(() {
                                      if (on) {
                                        _selectedTypes.add(entry.key);
                                      } else if (_selectedTypes.length > 1) {
                                        _selectedTypes.remove(entry.key);
                                      }
                                    });
                                  },
                                ),
                            ],
                          ),
                          AnimatedCrossFade(
                            duration: const Duration(milliseconds: 220),
                            crossFadeState: showCodeLang
                                ? CrossFadeState.showFirst
                                : CrossFadeState.showSecond,
                            firstChild: Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: DropdownButtonFormField<String>(
                                initialValue: _codeLanguage,
                                decoration: const InputDecoration(
                                  labelText: 'Code Quiz Language',
                                  prefixIcon: Icon(Icons.terminal_rounded),
                                ),
                                items: _codeLanguages
                                    .map(
                                      (lang) => DropdownMenuItem(
                                        value: lang,
                                        child: Text(
                                          lang == 'auto'
                                              ? 'Auto-detect from notes'
                                              : lang,
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (v) =>
                                    setState(() => _codeLanguage = v ?? 'auto'),
                              ),
                            ),
                            secondChild: const SizedBox.shrink(),
                          ),
                        ],
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: DropdownButtonFormField<String>(
                                initialValue: _difficulty,
                                decoration: const InputDecoration(
                                  labelText: 'Difficulty',
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'easy',
                                    child: Text('Easy'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'medium',
                                    child: Text('Medium'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'hard',
                                    child: Text('Hard'),
                                  ),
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
                                  DropdownMenuItem(
                                    value: 'en',
                                    child: Text('English'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'fil',
                                    child: Text('Filipino / Taglish'),
                                  ),
                                ],
                                onChanged: (v) =>
                                    setState(() => _language = v ?? 'en'),
                              ),
                            ),
                          ],
                        ),
                        if (_outputMode != 'reviewer_only') ...[
                          const SizedBox(height: 8),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            value: _instantCheck,
                            onChanged: (v) =>
                                setState(() => _instantCheck = v),
                            title: const Text('Instant Check Mode'),
                            subtitle: Text(
                              _instantCheck
                                  ? 'Reveals whether each answer is right immediately'
                                  : 'Exam Mode: answer everything first, then Submit Quiz',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _generating
                            ? null
                            : _generateExtractiveReviewer,
                        icon: const Icon(Icons.auto_fix_high_rounded),
                        label: Text(
                          _generating
                              ? (_progressLabel.isNotEmpty
                                    ? _progressLabel
                                    : 'Generating...')
                              : (_outputMode == 'reviewer_only'
                                    ? 'Generate Reviewer'
                                    : 'Generate ($_questionCount Items)'),
                        ),
                      ),
                      if (_generating)
                        TextButton.icon(
                          icon: const Icon(Icons.cancel_outlined, size: 16),
                          onPressed: () => _cancelToken?.cancel(),
                          label: const Text('Cancel'),
                        ),
                      if (_summaryPoints.isNotEmpty || _questions.isNotEmpty) ...[
                        OutlinedButton.icon(
                          onPressed: _saveReviewer,
                          icon: const Icon(Icons.save_rounded),
                          label: const Text('Save Locally'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _exportReviewerPdf,
                          icon: const Icon(Icons.picture_as_pdf_rounded),
                          label: const Text('Export PDF'),
                        ),
                        IconButton(
                          tooltip: 'Copy reviewer & quiz text',
                          icon: const Icon(Icons.copy_rounded),
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(
                                text: _buildPrintableSummaryText(),
                              ),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Copied reviewer & quiz text.'),
                              ),
                            );
                          },
                        ),
                      ],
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
          ),
          if (_summaryPoints.isNotEmpty && _outputMode != 'quiz_only') ...[
            const SizedBox(height: 14),
            AnimatedReveal(
              index: 1,
              enabled: animate,
              child: GlassCard(
                borderColor: AppColors.emerald.withValues(alpha: 0.35),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.summarize_rounded,
                          color: AppColors.emerald,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Study Key Points (${_summaryPoints.length})',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    for (final p in _summaryPoints)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text('• $p'),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (_questions.isNotEmpty) ...[
            const SizedBox(height: 14),
            AnimatedReveal(
              index: 2,
              enabled: animate,
              child: FuturisticHeroBanner(
                colors: const [
                  Color(0xFF312E81),
                  Color(0xFF1E3A8A),
                  Color(0xFF0E7490),
                ],
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.quiz_rounded, color: AppColors.cyan),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            allGraded
                                ? 'Quiz Complete: $correctTotal / ${_questions.length} (${((correctTotal / _questions.length) * 100).round()}%)'
                                : 'Interactive Quiz (${_questions.length} Items)',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(color: Colors.white),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black26,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            'Score: $correctTotal/${_questions.length}',
                            style: const TextStyle(
                              color: AppColors.emerald,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TweenAnimationBuilder<double>(
                      tween: Tween(
                        begin: 0,
                        end: _questions.isEmpty
                            ? 0
                            : (_instantCheck ? gradedCount : readyInExamCount) /
                                  _questions.length,
                      ),
                      duration: const Duration(milliseconds: 280),
                      builder: (context, val, _) => ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(
                          value: val.clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: Colors.black26,
                          color: AppColors.cyan,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (!_instantCheck && !_examSubmitted)
                          FilledButton.icon(
                            onPressed: _submitExam,
                            icon: const Icon(Icons.fact_check_rounded),
                            label: Text(
                              'Submit Quiz ($readyInExamCount/${_questions.length})',
                            ),
                          ),
                        if (hasMissed)
                          FilledButton.tonalIcon(
                            onPressed: _retryMissedOnly,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Retry Missed Only'),
                          ),
                        if (_allQuestions.length > _questions.length)
                          OutlinedButton.icon(
                            onPressed: _retryAllQuestions,
                            icon: const Icon(Icons.replay_rounded),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white38),
                            ),
                            label: Text('Retry All (${_allQuestions.length})'),
                          ),
                        OutlinedButton.icon(
                          icon: const Icon(Icons.restart_alt_rounded, size: 18),
                          onPressed: () => setState(_resetQuizState),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white38),
                          ),
                          label: const Text('Reset Answers'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (int i = 0; i < _questions.length; i++)
              _buildQuestionCard(context, i, _questions[i], animate),
          ],
        ],
      ),
    );
  }

  Widget _buildQuestionCard(
    BuildContext context,
    int index,
    Map<String, dynamic> q,
    bool animate,
  ) {
    final typeLabel = (q['type'] ?? 'Question').toString();
    final prompt = (q['prompt'] ?? '').toString();
    final answer = (q['answer'] ?? '').toString();
    final explanation = (q['explanation'] ?? '').toString();
    final codeSnippet = (q['codeSnippet'] ?? '').toString().trim();
    final codeLang = (q['codeLanguage'] ?? 'CODE').toString();
    final options =
        (q['options'] as List?)
            ?.map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList() ??
        const <String>[];

    final isGraded = _checked[index] == true;
    final isRight = _isCorrect[index] == true;
    final selectedOpt = _selectedChoice[index];

    Color? borderColor;
    if (isGraded) {
      borderColor = isRight ? AppColors.emerald : AppColors.coral;
    } else if (typeLabel.toLowerCase().contains('code')) {
      borderColor = AppColors.cyan.withValues(alpha: 0.45);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AnimatedReveal(
        index: index.clamp(0, 6),
        enabled: animate,
        child: GlassCard(
          borderColor: borderColor,
          glowColor: isGraded
              ? (isRight ? AppColors.emerald : AppColors.coral)
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.violet.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${index + 1} / ${_questions.length}',
                      style: const TextStyle(
                        color: AppColors.violetSoft,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(typeLabel),
                  ),
                  const Spacer(),
                  if (isGraded)
                    Icon(
                      isRight
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      color: isRight ? AppColors.emerald : AppColors.coral,
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(prompt, style: Theme.of(context).textTheme.titleSmall),
              if (codeSnippet.isNotEmpty)
                CodeSnippetBox(code: codeSnippet, language: codeLang),
              const SizedBox(height: 10),
              if (options.isNotEmpty) ...[
                for (int o = 0; o < options.length; o++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _ChoiceOptionTile(
                      letter: String.fromCharCode(65 + o),
                      text: options[o],
                      selected: selectedOpt == options[o],
                      graded: isGraded,
                      isCorrectAnswer: _gradeAnswer(q, options[o]),
                      onTap: () {
                        setState(() {
                          _selectedChoice[index] = options[o];
                          if (_instantCheck) {
                            _checked[index] = true;
                            _isCorrect[index] = _gradeAnswer(q, options[o]);
                          }
                        });
                      },
                    ),
                  ),
              ] else ...[
                TextField(
                  controller: _controllerFor(index),
                  readOnly: isGraded,
                  minLines: 1,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: typeLabel.toLowerCase().contains('enum')
                        ? 'Type comma-separated answers'
                        : 'Type your answer',
                    hintText: typeLabel.toLowerCase().contains('blank')
                        ? 'Fill in the missing word/term...'
                        : 'Enter your answer...',
                  ),
                  onChanged: (_) {
                    if (!_instantCheck) setState(() {});
                  },
                  onSubmitted: (_) {
                    if (_instantCheck && !isGraded) _checkTypedQuestion(index);
                  },
                ),
                if (!isGraded && _instantCheck) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: () => _checkTypedQuestion(index),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Check Answer'),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.visibility_rounded, size: 18),
                        onPressed: () => _revealTypedQuestion(index),
                        label: const Text('Reveal Answer'),
                      ),
                    ],
                  ),
                ],
              ],
              if (isGraded) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (isRight ? AppColors.emerald : AppColors.coral)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (isRight ? AppColors.emerald : AppColors.coral)
                          .withValues(alpha: 0.40),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Correct Answer: $answer',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: isRight ? AppColors.emerald : AppColors.coral,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (explanation.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          explanation,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ChoiceOptionTile extends StatelessWidget {
  const _ChoiceOptionTile({
    required this.letter,
    required this.text,
    required this.selected,
    required this.graded,
    required this.isCorrectAnswer,
    required this.onTap,
  });

  final String letter;
  final String text;
  final bool selected;
  final bool graded;
  final bool isCorrectAnswer;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Color borderColor = theme.colorScheme.outline;
    Color fillColor = theme.colorScheme.surfaceContainerHighest.withValues(
      alpha: 0.35,
    );

    if (graded) {
      if (isCorrectAnswer) {
        borderColor = AppColors.emerald;
        fillColor = AppColors.emerald.withValues(alpha: 0.16);
      } else if (selected) {
        borderColor = AppColors.coral;
        fillColor = AppColors.coral.withValues(alpha: 0.16);
      }
    } else if (selected) {
      borderColor = AppColors.cyan;
      fillColor = AppColors.cyan.withValues(alpha: 0.14);
    }

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: graded ? null : onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: fillColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: borderColor,
            width: selected || (graded && isCorrectAnswer) ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: borderColor.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                letter,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
          ],
        ),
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
  String _selectedDeck = 'All';
  bool _cramMode = false;
  List<String> _cramQueueIds = [];
  String _search = '';

  Future<void> _addOrEditCard({FlashcardModel? existing}) async {
    final deckCtrl = TextEditingController(
      text: existing?.deckTitle ?? (_selectedDeck == 'All' ? 'General' : _selectedDeck),
    );
    final frontCtrl = TextEditingController(text: existing?.front ?? '');
    final backCtrl = TextEditingController(text: existing?.back ?? '');

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
        title: FuturisticDialogHeader(
          icon: existing == null ? Icons.style_rounded : Icons.edit_rounded,
          title: existing == null ? 'New Flashcard' : 'Edit Flashcard',
          subtitle: 'SM-2 spaced repetition deck card',
          accent: AppColors.violet,
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FuturisticFormSection(
                label: 'Deck',
                accent: AppColors.violet,
                child: TextField(
                  controller: deckCtrl,
                  decoration: const InputDecoration(
                    hintText: 'General / Biology / IT315',
                    prefixIcon: Icon(Icons.folder_outlined),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              FuturisticFormSection(
                label: 'Question / Front *',
                accent: AppColors.cyan,
                child: TextField(
                  controller: frontCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Prompt or term',
                    prefixIcon: Icon(Icons.help_outline_rounded),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              FuturisticFormSection(
                label: 'Answer / Back *',
                accent: AppColors.emerald,
                child: TextField(
                  controller: backCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    hintText: 'Definition or explanation',
                    prefixIcon: Icon(Icons.lightbulb_outline_rounded),
                  ),
                ),
              ),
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
              if (frontCtrl.text.trim().isEmpty ||
                  backCtrl.text.trim().isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Enter both Front and Back text.'),
                  ),
                );
                return;
              }
              Navigator.of(ctx).pop(true);
            },
            label: Text(existing == null ? 'Add' : 'Save'),
          ),
        ],
      ),
    );

    if (ok == true && mounted) {
      await ref
          .read(flashcardsProvider.notifier)
          .upsert(
            FlashcardModel(
              id: existing?.id ?? _uuid.v4(),
              deckTitle: deckCtrl.text.trim().isEmpty
                  ? 'General'
                  : deckCtrl.text.trim(),
              front: frontCtrl.text.trim(),
              back: backCtrl.text.trim(),
              nextReviewAt: existing?.nextReviewAt ?? DateTime.now().toUtc(),
              repetitions: existing?.repetitions ?? 0,
              intervalDays: existing?.intervalDays ?? 0,
              easeFactor: existing?.easeFactor ?? 2.5,
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final allCards = ref.watch(flashcardsProvider);
    final decks = ['All', ...{for (final c in allCards) c.deckTitle}];
    final activeDeck = decks.contains(_selectedDeck) ? _selectedDeck : 'All';
    final deckFiltered = activeDeck == 'All'
        ? allCards
        : allCards.where((c) => c.deckTitle == activeDeck).toList();
    final q = _search.trim().toLowerCase();
    final cards = q.isEmpty
        ? deckFiltered
        : deckFiltered
              .where(
                (c) =>
                    c.front.toLowerCase().contains(q) ||
                    c.back.toLowerCase().contains(q) ||
                    c.deckTitle.toLowerCase().contains(q),
              )
              .toList();
    final now = DateTime.now().toUtc();
    final due = cards.where((c) => !c.nextReviewAt.isAfter(now)).toList();
    final mastered = cards.where((c) => c.intervalDays >= 6).length;

    final cramQueue = _cramMode
        ? _cramQueueIds
              .map((id) => cards.where((c) => c.id == id).firstOrNull)
              .whereType<FlashcardModel>()
              .toList()
        : const <FlashcardModel>[];

    FlashcardModel? current;
    if (_cramMode && cramQueue.isNotEmpty) {
      current = cramQueue.first;
    } else if (!_cramMode && due.isNotEmpty) {
      current = due.first;
    }

    return Scaffold(
      appBar: AppBar(title: const Text('MemoryBoost (SM-2)')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addOrEditCard(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Card'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MEMORYBOOST SM-2 ENGINE',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.cyan,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _cramMode
                      ? 'Cram All Mode Active'
                      : '${due.length} Card(s) Ready to Review',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Due Now',
                        value: '${due.length}',
                        icon: Icons.bolt_rounded,
                        accent: AppColors.amber,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Total',
                        value: '${cards.length}',
                        icon: Icons.style_rounded,
                        accent: AppColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Mastered',
                        value: '$mastered',
                        icon: Icons.verified_rounded,
                        accent: AppColors.emerald,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (allCards.isNotEmpty) ...[
            const SizedBox(height: 10),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Search cards or decks...',
              ),
              onChanged: (v) => setState(() {
                _search = v;
                _showBack = false;
                if (_cramMode) {
                  final nextQ = v.trim().toLowerCase();
                  final filtered = nextQ.isEmpty
                      ? deckFiltered
                      : deckFiltered
                            .where(
                              (c) =>
                                  c.front.toLowerCase().contains(nextQ) ||
                                  c.back.toLowerCase().contains(nextQ) ||
                                  c.deckTitle.toLowerCase().contains(nextQ),
                            )
                            .toList();
                  _cramQueueIds = filtered.map((c) => c.id).toList();
                }
              }),
            ),
          ],
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final d in decks) ...[
                  ChoiceChip(
                    label: Text(d),
                    selected: activeDeck == d,
                    onSelected: (_) => setState(() {
                      _selectedDeck = d;
                      final nextDeckCards = d == 'All'
                          ? allCards
                          : allCards.where((c) => c.deckTitle == d).toList();
                      _cramQueueIds = nextDeckCards.map((c) => c.id).toList();
                      _showBack = false;
                    }),
                  ),
                  const SizedBox(width: 6),
                ],
                FilterChip(
                  avatar: const Icon(Icons.flash_on_rounded, size: 16),
                  label: const Text('Cram All'),
                  selected: _cramMode,
                  onSelected: (v) => setState(() {
                    _cramMode = v;
                    _cramQueueIds = v ? cards.map((c) => c.id).toList() : [];
                    _showBack = false;
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (current == null)
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cards.isEmpty
                        ? 'No flashcards yet. Tap "Add Card" to start a deck.'
                        : (_cramMode
                              ? 'Cram session finished for all ${cards.length} card(s)! Zero SM-2 intervals were overwritten.'
                              : 'All ${cards.length} card(s) reviewed! Enable "Cram All" above to practice ahead.'),
                  ),
                  if (_cramMode && cards.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      onPressed: () => setState(() {
                        _cramQueueIds = cards.map((c) => c.id).toList();
                        _showBack = false;
                      }),
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text('Restart Cram Queue'),
                    ),
                  ],
                ],
              ),
            )
          else
            GlassCard(
              borderColor: _showBack ? AppColors.emerald : AppColors.cyan,
              onTap: () => setState(() => _showBack = !_showBack),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _cramMode
                              ? 'Deck: ${current.deckTitle} · ${cramQueue.length} remaining in cram'
                              : 'Deck: ${current.deckTitle} (${due.length} due)',
                          style: Theme.of(context).textTheme.labelMedium,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: (_showBack ? AppColors.emerald : AppColors.cyan)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          _showBack ? 'ANSWER' : 'TAP TO FLIP',
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: _showBack ? AppColors.emerald : AppColors.cyan,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    transitionBuilder: (child, anim) =>
                        FadeTransition(opacity: anim, child: child),
                    child: Align(
                      key: ValueKey('${current.id}_$_showBack'),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        _showBack ? current.back : current.front,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _showBack
                        ? (_cramMode
                              ? 'Practice recall (SM-2 schedule unchanged):'
                              : 'Rate recall quality (SM-2):')
                        : 'Tap card to reveal answer',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  if (_showBack) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final q in [
                          (0, 'Again', Icons.replay_rounded),
                          (3, 'Hard', Icons.bolt_rounded),
                          (4, 'Good', Icons.thumb_up_outlined),
                          (5, 'Easy', Icons.verified_rounded),
                        ])
                          FilledButton.tonalIcon(
                            icon: Icon(q.$3, size: 16),
                            onPressed: () async {
                              if (_cramMode) {
                                final id = current!.id;
                                setState(() {
                                  _showBack = false;
                                  _cramQueueIds.remove(id);
                                  if (q.$1 == 0) {
                                    _cramQueueIds.add(id);
                                  }
                                });
                                return;
                              }
                              final next = Sm2FlashcardEngine.review(
                                current!,
                                q.$1,
                              );
                              await ref
                                  .read(flashcardsProvider.notifier)
                                  .upsert(next);
                              setState(() => _showBack = false);
                            },
                            label: Text(q.$2),
                          ),
                        if (_cramMode && cramQueue.length > 1)
                          OutlinedButton.icon(
                            onPressed: () => setState(() {
                              _showBack = false;
                              final first = _cramQueueIds.removeAt(0);
                              _cramQueueIds.add(first);
                            }),
                            icon: const Icon(Icons.skip_next_rounded),
                            label: const Text('Skip to End'),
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
                onTap: () => _addOrEditCard(existing: c),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.style_rounded,
                    color: AppColors.violet,
                  ),
                  title: Text(c.front),
                  subtitle: Text(
                    '${c.deckTitle} · Interval: ${c.intervalDays}d · Next: ${AppStrings.formatDate(c.nextReviewAt)}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit flashcard',
                        icon: const Icon(Icons.edit_rounded),
                        onPressed: () => _addOrEditCard(existing: c),
                      ),
                      IconButton(
                        tooltip: 'Delete flashcard',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () async {
                          final ok = await showConfirmDeleteDialog(
                            context,
                            title: 'Delete Flashcard?',
                            message: 'Remove "${c.front}"?',
                          );
                          if (ok) {
                            await ref
                                .read(flashcardsProvider.notifier)
                                .remove(c.id);
                            if (mounted) {
                              setState(() {
                                _showBack = false;
                                _cramQueueIds.remove(c.id);
                              });
                            }
                          }
                        },
                      ),
                    ],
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
  String _selectedSubjectId = 'all';

  Future<void> _addOrEditComponent({GradeComponentModel? existing}) async {
    final subjects = ref.read(subjectsProvider);
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final weightCtrl = TextEditingController(
      text: existing != null
          ? existing.weightPercent.toStringAsFixed(0)
          : '20',
    );
    final scoreCtrl = TextEditingController(
      text: existing?.scorePercent?.toStringAsFixed(1) ?? '',
    );
    var subjectId = existing?.subjectId ??
        (_selectedSubjectId == 'all' ? 'default' : _selectedSubjectId);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          title: FuturisticDialogHeader(
            icon: existing == null ? Icons.grade_rounded : Icons.edit_rounded,
            title: existing == null
                ? 'Add Grade Component'
                : 'Edit Grade Component',
            subtitle: 'Track weights & simulate finals target',
            accent: AppColors.emerald,
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (subjects.isNotEmpty) ...[
                  FuturisticFormSection(
                    label: 'Subject',
                    accent: AppColors.violet,
                    child: DropdownButtonFormField<String>(
                      initialValue: subjects.any((s) => s.id == subjectId)
                          ? subjectId
                          : 'default',
                      items: [
                        const DropdownMenuItem(
                          value: 'default',
                          child: Text('General'),
                        ),
                        for (final s in subjects)
                          DropdownMenuItem(value: s.id, child: Text(s.title)),
                      ],
                      onChanged: (v) =>
                          setDlg(() => subjectId = v ?? 'default'),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                FuturisticFormSection(
                  label: 'Component Name *',
                  accent: AppColors.cyan,
                  child: TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      hintText: 'e.g., Midterm Exam',
                      prefixIcon: Icon(Icons.assignment_outlined),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FuturisticFormSection(
                  label: 'Weight (%) *',
                  accent: AppColors.amber,
                  child: TextField(
                    controller: weightCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.percent_rounded),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                FuturisticFormSection(
                  label: 'Score (%) — leave blank if pending',
                  accent: AppColors.emerald,
                  child: TextField(
                    controller: scoreCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.score_rounded),
                    ),
                  ),
                ),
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
                final w = double.tryParse(weightCtrl.text.trim());
                if (nameCtrl.text.trim().isEmpty ||
                    w == null ||
                    w <= 0 ||
                    w > 100) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Enter a component name and weight between 1 and 100.',
                      ),
                    ),
                  );
                  return;
                }
                final rawScore = scoreCtrl.text.trim();
                if (rawScore.isNotEmpty) {
                  final s = double.tryParse(rawScore);
                  if (s == null || s < 0 || s > 100) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Score must be between 0 and 100 (or leave blank if pending).',
                        ),
                      ),
                    );
                    return;
                  }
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
      final sanitizedSubjectId =
          subjects.any((s) => s.id == subjectId) ? subjectId : 'default';
      final rawScore = scoreCtrl.text.trim();
      final score = rawScore.isEmpty ? null : double.tryParse(rawScore);
      await ref
          .read(gradesProvider.notifier)
          .upsert(
            GradeComponentModel(
              id: existing?.id ?? _uuid.v4(),
              subjectId: sanitizedSubjectId,
              name: nameCtrl.text.trim(),
              weightPercent: double.parse(weightCtrl.text.trim()),
              scorePercent: score,
            ),
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    final subjects = ref.watch(subjectsProvider);
    final allItems = ref.watch(gradesProvider);
    final validSubjectIds = {'all', 'default', for (final s in subjects) s.id};
    final effectiveSelected =
        validSubjectIds.contains(_selectedSubjectId) ? _selectedSubjectId : 'all';

    String normalizedSubId(GradeComponentModel g) =>
        (g.subjectId == 'default' || subjects.any((s) => s.id == g.subjectId))
        ? g.subjectId
        : 'default';

    String subjectLabel(String sid) => sid == 'default'
        ? 'General'
        : (subjects.where((s) => s.id == sid).firstOrNull?.title ?? 'General');

    final isAllSubjectsView = effectiveSelected == 'all';
    final Map<String, List<GradeComponentModel>> groupedBySubject = {};
    for (final g in allItems) {
      final sid = normalizedSubId(g);
      groupedBySubject.putIfAbsent(sid, () => []).add(g);
    }

    final items = isAllSubjectsView
        ? allItems
        : allItems.where((g) => normalizedSubId(g) == effectiveSelected).toList();
    final summary = GradeCalculator.compute(items);
    final required = isAllSubjectsView
        ? null
        : GradeCalculator.requiredRemainingScore(
            items: items,
            targetFinalPercent: _targetFinal,
          );
    final subjectSummaries = {
      for (final entry in groupedBySubject.entries)
        entry.key: GradeCalculator.compute(entry.value),
    };
    final gradedSubjectAvgs = subjectSummaries.values
        .map((s) => s.currentAveragePercent)
        .whereType<double>()
        .toList();
    final overallMultiAvg = gradedSubjectAvgs.isEmpty
        ? null
        : gradedSubjectAvgs.reduce((a, b) => a + b) / gradedSubjectAvgs.length;

    return Scaffold(
      appBar: AppBar(title: const Text('GradeTrack & Simulator')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addOrEditComponent(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Component'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          FuturisticHeroBanner(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'GRADETRACK & FINALS SIMULATOR',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: AppColors.cyan,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isAllSubjectsView
                      ? (overallMultiAvg == null
                            ? 'Configure Weights & Scores'
                            : 'All-Subject Mean: ${overallMultiAvg.toStringAsFixed(2)}%')
                      : (summary.currentAveragePercent == null
                            ? 'Configure Weights & Scores'
                            : 'Graded Avg: ${summary.currentAveragePercent!.toStringAsFixed(2)}%'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FuturisticStatBox(
                        label: isAllSubjectsView ? 'Subjects' : 'Weight Set',
                        value: isAllSubjectsView
                            ? '${groupedBySubject.length}'
                            : '${summary.totalWeightPercent.toStringAsFixed(0)}%',
                        icon: Icons.pie_chart_rounded,
                        accent: isAllSubjectsView
                            ? AppColors.violet
                            : (summary.isWeightValid
                                  ? AppColors.emerald
                                  : AppColors.amber),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Current Avg',
                        value: isAllSubjectsView
                            ? (overallMultiAvg == null
                                  ? '--'
                                  : '${overallMultiAvg.toStringAsFixed(1)}%')
                            : (summary.currentAveragePercent == null
                                  ? '--'
                                  : '${summary.currentAveragePercent!.toStringAsFixed(1)}%'),
                        icon: Icons.trending_up_rounded,
                        accent: AppColors.cyan,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FuturisticStatBox(
                        label: 'Needed',
                        value: isAllSubjectsView
                            ? 'Per Subj'
                            : (required == null
                                  ? 'Done'
                                  : '${required.toStringAsFixed(1)}%'),
                        icon: Icons.flag_rounded,
                        accent: AppColors.violet,
                      ),
                    ),
                  ],
                ),
                if (!isAllSubjectsView) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      minHeight: 7,
                      value: (summary.totalWeightPercent / 100).clamp(0.0, 1.0),
                      color: summary.isWeightValid
                          ? AppColors.emerald
                          : AppColors.amber,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (subjects.isNotEmpty) ...[
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('All Subjects'),
                    selected: effectiveSelected == 'all',
                    onSelected: (_) =>
                        setState(() => _selectedSubjectId = 'all'),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    label: const Text('General'),
                    selected: effectiveSelected == 'default',
                    onSelected: (_) =>
                        setState(() => _selectedSubjectId = 'default'),
                  ),
                  for (final s in subjects) ...[
                    const SizedBox(width: 6),
                    ChoiceChip(
                      label: Text(s.title),
                      selected: effectiveSelected == s.id,
                      onSelected: (_) =>
                          setState(() => _selectedSubjectId = s.id),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (isAllSubjectsView) ...[
            for (final entry in groupedBySubject.entries) ...[
              Builder(
                builder: (context) {
                  final subSummary = subjectSummaries[entry.key]!;
                  final subReq = GradeCalculator.requiredRemainingScore(
                    items: entry.value,
                    targetFinalPercent: _targetFinal,
                  );
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GlassCard(
                      borderColor: subSummary.isWeightValid
                          ? AppColors.emerald
                          : AppColors.amber,
                      onTap: () =>
                          setState(() => _selectedSubjectId = entry.key),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  subjectLabel(entry.key),
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              TextButton(
                                onPressed: () => setState(
                                  () => _selectedSubjectId = entry.key,
                                ),
                                child: const Text('Simulate'),
                              ),
                            ],
                          ),
                          Text(
                            'Weight: ${subSummary.totalWeightPercent.toStringAsFixed(1)}% ${subSummary.isWeightValid ? "(Valid 100%)" : "(Target 100%)"} · Avg: ${subSummary.currentAveragePercent != null ? "${subSummary.currentAveragePercent!.toStringAsFixed(2)}%" : "Pending"}',
                          ),
                          if (subReq != null)
                            Text(
                              'To reach ${_targetFinal.toStringAsFixed(0)}%: ${subReq.toStringAsFixed(1)}% needed on remaining work.',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ] else
          GlassCard(
            borderColor: summary.isWeightValid
                ? AppColors.emerald
                : AppColors.amber,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Unofficial Grade Summary (${subjectLabel(effectiveSelected)})',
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
                      : 'Formula: (${_targetFinal.toStringAsFixed(1)} - ${summary.earnedWeightedPoints.toStringAsFixed(2)}) / ${(100 - summary.scoredWeightPercent).toStringAsFixed(1)}% = ${required.toStringAsFixed(2)}% needed on remaining work.${required > 100 ? " (Target >100% — adjust target or ungraded weights.)" : ""}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: required != null && required > 100
                        ? AppColors.coral
                        : null,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('No grade components in this view yet.'),
                  const SizedBox(height: 8),
                  FilledButton.tonalIcon(
                    onPressed: () => _addOrEditComponent(),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add Component'),
                  ),
                ],
              ),
            ),
          for (final g in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: GlassCard(
                onTap: () => _addOrEditComponent(existing: g),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    g.scorePercent != null
                        ? Icons.check_circle_outline_rounded
                        : Icons.pending_outlined,
                    color: g.scorePercent != null
                        ? AppColors.emerald
                        : AppColors.amber,
                  ),
                  title: Text(g.name),
                  subtitle: Text(
                    'Weight: ${g.weightPercent.toStringAsFixed(1)}% · Score: ${g.scorePercent != null ? "${g.scorePercent!.toStringAsFixed(1)}%" : "Pending"}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit grade item',
                        icon: const Icon(Icons.edit_rounded),
                        onPressed: () => _addOrEditComponent(existing: g),
                      ),
                      IconButton(
                        tooltip: 'Remove grade item',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () async {
                          final ok = await showConfirmDeleteDialog(
                            context,
                            title: 'Delete Grade Component?',
                            message: 'Remove "${g.name}"?',
                          );
                          if (ok) {
                            await ref.read(gradesProvider.notifier).remove(g.id);
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
