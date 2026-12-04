import '../../core/l10n/app_strings.dart';
import '../models/app_models.dart';

class ExtractedAnnouncementDraft {
  const ExtractedAnnouncementDraft({
    required this.suggestedTitle,
    required this.detectedDates,
    required this.hasAmbiguousDate,
    required this.detectedAmountsCentavos,
    required this.requirements,
    required this.isCancellation,
    required this.confidenceLabel,
  });

  final String suggestedTitle;
  final List<DateTime> detectedDates;
  final bool hasAmbiguousDate;
  final List<int> detectedAmountsCentavos;
  final List<String> requirements;
  final bool isCancellation;
  final String confidenceLabel;
}

class SmartUpdateDiff {
  const SmartUpdateDiff({
    required this.task,
    required this.changeSummary,
    this.proposedDueDate,
    this.proposeCancel = false,
  });

  final TaskModel task;
  final String changeSummary;
  final DateTime? proposedDueDate;
  final bool proposeCancel;
}

/// English, Filipino & Taglish deterministic intelligence (#4, #5, #7, #9, #17, #47).
class LanguageIntelligence {
  const LanguageIntelligence._();

  static const Map<String, int> _weekdayTokens = {
    'monday': 1,
    'mon': 1,
    'lunes': 1,
    'tuesday': 2,
    'tue': 2,
    'martes': 2,
    'wednesday': 3,
    'wed': 3,
    'miyerkules': 3,
    'thursday': 4,
    'thu': 4,
    'huwebes': 4,
    'friday': 5,
    'fri': 5,
    'biyernes': 5,
    'saturday': 6,
    'sat': 6,
    'sabado': 6,
    'sunday': 7,
    'sun': 7,
    'linggo': 7,
  };

  static const Map<String, int> _monthTokens = {
    'jan': 1,
    'january': 1,
    'enero': 1,
    'feb': 2,
    'february': 2,
    'pebrero': 2,
    'mar': 3,
    'march': 3,
    'marso': 3,
    'apr': 4,
    'april': 4,
    'abril': 4,
    'may': 5,
    'mayo': 5,
    'jun': 6,
    'june': 6,
    'hunyo': 6,
    'jul': 7,
    'july': 7,
    'hulyo': 7,
    'aug': 8,
    'august': 8,
    'agosto': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'setyembre': 9,
    'oct': 10,
    'october': 10,
    'oktubre': 10,
    'nov': 11,
    'november': 11,
    'nobyembre': 11,
    'dec': 12,
    'december': 12,
    'disyembre': 12,
  };

  /// #4 SnapMerge — merges multiple captures, deduplicating overlapping lines in order.
  static String mergeCaptures(List<String> blocks) {
    final seen = <String>{};
    final out = <String>[];
    for (final block in blocks) {
      for (final rawLine in block.split('\n')) {
        final line = rawLine.trim();
        if (line.isEmpty) continue;
        final normalized = line.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
        if (seen.add(normalized)) {
          out.add(line);
        }
      }
    }
    return out.join('\n');
  }

  /// #9 & #17 Extracts title, EN/FIL/Taglish dates, amounts, and checklist requirements.
  static ExtractedAnnouncementDraft parseAnnouncement(
    String rawText, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final lower = rawText.toLowerCase();
    final lines = rawText
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    final suggestedTitle = lines.isNotEmpty
        ? (lines.first.length > 72
              ? '${lines.first.substring(0, 72)}...'
              : lines.first)
        : 'Scanned Announcement';

    final dates = <DateTime>[];
    bool ambiguous = false;

    // Relative EN / FIL tokens
    if (lower.contains('today') || lower.contains('ngayon')) {
      dates.add(DateTime(ref.year, ref.month, ref.day, 17, 0));
    }
    if (lower.contains('tomorrow') || lower.contains('bukas')) {
      final d = ref.add(const Duration(days: 1));
      dates.add(DateTime(d.year, d.month, d.day, 17, 0));
    }
    if (lower.contains('next week') || lower.contains('susunod na linggo')) {
      final d = ref.add(const Duration(days: 7));
      dates.add(DateTime(d.year, d.month, d.day, 17, 0));
    }

    // Weekday tokens (e.g. "sa Biyernes", "on Friday")
    for (final entry in _weekdayTokens.entries) {
      if (RegExp('\\b${entry.key}\\b').hasMatch(lower)) {
        int diff = (entry.value - ref.weekday) % 7;
        if (diff == 0) diff = 7;
        final d = ref.add(Duration(days: diff));
        dates.add(DateTime(d.year, d.month, d.day, 17, 0));
      }
    }

    // Named Month + Day (e.g., "Dec 12", "Disyembre 15, 2026")
    final monthPattern = RegExp(
      '\\b(${_monthTokens.keys.join('|')})\\s+(\\d{1,2})(?:,?\\s+(\\d{4}))?\\b',
    );
    for (final m in monthPattern.allMatches(lower)) {
      final month = _monthTokens[m.group(1)!]!;
      final day = int.parse(m.group(2)!);
      final year = m.group(3) != null ? int.parse(m.group(3)!) : ref.year;
      if (day >= 1 && day <= 31) {
        dates.add(DateTime(year, month, day, 17, 0));
      }
    }

    // Numeric MM/DD or DD/MM (flag ambiguous if both <= 12)
    final slashDate = RegExp(r'\b(\d{1,2})[/-](\d{1,2})(?:[/-](\d{2,4}))?\b');
    for (final m in slashDate.allMatches(lower)) {
      final first = int.parse(m.group(1)!);
      final second = int.parse(m.group(2)!);
      int year = ref.year;
      if (m.group(3) != null) {
        final rawY = int.parse(m.group(3)!);
        year = rawY < 100 ? 2000 + rawY : rawY;
      }
      if (first >= 1 && first <= 12 && second >= 1 && second <= 31) {
        if (first <= 12 && second <= 12 && first != second) {
          ambiguous = true;
        }
        dates.add(DateTime(year, first, second, 17, 0));
      }
    }

    // PHP amounts: ₱150.00, PHP 250, P100
    final amounts = <int>[];
    final amtPattern = RegExp(
      r'(?:₱|php|p)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)',
      caseSensitive: false,
    );
    for (final m in amtPattern.allMatches(rawText)) {
      final parsed = Money.tryParse(m.group(1)!);
      if (parsed != null && parsed.centavos > 0) {
        amounts.add(parsed.centavos);
      }
    }

    // Checklist / requirement lines
    final reqs = <String>[];
    for (final line in lines) {
      final lLower = line.toLowerCase();
      if (line.startsWith('-') ||
          line.startsWith('•') ||
          RegExp(r'^\d+[.)]\s').hasMatch(line) ||
          lLower.contains('submit') ||
          lLower.contains('bring') ||
          lLower.contains('ipasa') ||
          lLower.contains('magdala') ||
          lLower.contains('requirement') ||
          lLower.contains('kailangan')) {
        reqs.add(line.replaceFirst(RegExp(r'^[-•\d.)\s]+'), '').trim());
      }
    }

    final isCancellation =
        lower.contains('cancel') ||
        lower.contains('kansela') ||
        lower.contains('walang pasok') ||
        lower.contains('no class');

    final confidence = dates.isNotEmpty || amounts.isNotEmpty || reqs.isNotEmpty
        ? (ambiguous ? 'Medium (Ambiguous date)' : 'High (Local Rules)')
        : 'Low (Verify manually)';

    return ExtractedAnnouncementDraft(
      suggestedTitle: suggestedTitle,
      detectedDates: dates,
      hasAmbiguousDate: ambiguous,
      detectedAmountsCentavos: amounts,
      requirements: reqs,
      isCancellation: isCancellation,
      confidenceLabel: confidence,
    );
  }

  /// #47 Parse Taglish/EN spoken finance draft like "Gumastos ng 120 sa lunch" or "Spent 50 jeepney".
  static ({String title, int? centavos, TransactionType type, String category})
  parseVoiceFinanceDraft(String spoken) {
    final lower = spoken.toLowerCase();
    final isIncome =
        lower.contains('baon') ||
        lower.contains('allowance') ||
        lower.contains('income') ||
        lower.contains('natanggap') ||
        lower.contains('sahod');

    final numMatch = RegExp(r'(\d+(?:[.,]\d{1,2})?)').firstMatch(spoken);
    final centavos = numMatch != null
        ? Money.tryParse(numMatch.group(1)!.replaceAll(',', ''))?.centavos
        : null;

    String category = isIncome ? 'Allowance' : 'Other';
    if (lower.contains('jeep') ||
        lower.contains('fare') ||
        lower.contains('pamasahe') ||
        lower.contains('tricycle')) {
      category = 'Transport';
    } else if (lower.contains('lunch') ||
        lower.contains('dinner') ||
        lower.contains('food') ||
        lower.contains('kain') ||
        lower.contains('merienda') ||
        lower.contains('canteen')) {
      category = 'Food';
    } else if (lower.contains('print') ||
        lower.contains('book') ||
        lower.contains('school') ||
        lower.contains('papel')) {
      category = 'School';
    }

    return (
      title: spoken.trim().isEmpty ? 'Voice Draft' : spoken.trim(),
      centavos: centavos,
      type: isIncome ? TransactionType.income : TransactionType.expense,
      category: category,
    );
  }

  /// #5 SmartUpdate — detects potential deadline changes/cancellations against tasks.
  static List<SmartUpdateDiff> detectTaskUpdates({
    required String newAnnouncementText,
    required List<TaskModel> existingTasks,
  }) {
    final draft = parseAnnouncement(newAnnouncementText);
    final lower = newAnnouncementText.toLowerCase();
    final isMove =
        lower.contains('move') ||
        lower.contains('resched') ||
        lower.contains('extend') ||
        lower.contains('postpone') ||
        lower.contains('lipat') ||
        draft.isCancellation;
    if (!isMove) return const [];

    final diffs = <SmartUpdateDiff>[];
    for (final t in existingTasks) {
      if (t.status == TaskStatus.completed || t.status == TaskStatus.trashed) {
        continue;
      }
      final keywords = t.title
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .where((w) => w.length >= 3);
      final matched = keywords.any((kw) => lower.contains(kw));
      if (!matched) continue;

      if (draft.isCancellation) {
        diffs.add(
          SmartUpdateDiff(
            task: t,
            changeSummary: 'Detected cancellation notice for "${t.title}".',
            proposeCancel: true,
          ),
        );
      } else if (draft.detectedDates.isNotEmpty) {
        final newDate = draft.detectedDates.first;
        diffs.add(
          SmartUpdateDiff(
            task: t,
            changeSummary:
                'Move "${t.title}" due date to ${AppStrings.formatDate(newDate)}',
            proposedDueDate: newDate,
          ),
        );
      }
    }
    return diffs;
  }

  /// #7 AskSnap — strictly grounded local assistant over stored records.
  /// Never fabricates facts not present in the supplied database lists.
  static String answerLocalQuery({
    required String query,
    required List<TaskModel> tasks,
    required List<ScheduleEntryModel> schedules,
    required List<LedgerTransactionModel> transactions,
  }) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return 'Ask me about your stored deadlines, classes, or peso expenses.';
    }

    if (q.contains('deadline') ||
        q.contains('task') ||
        q.contains('due') ||
        q.contains('gawain')) {
      final active =
          tasks
              .where(
                (t) =>
                    t.status == TaskStatus.todo ||
                    t.status == TaskStatus.inProgress,
              )
              .toList()
            ..sort((a, b) {
              if (a.dueDate == null && b.dueDate == null) return 0;
              if (a.dueDate == null) return 1;
              if (b.dueDate == null) return -1;
              return a.dueDate!.compareTo(b.dueDate!);
            });
      if (active.isEmpty) {
        return 'Based on your local records, you have 0 pending deadlines.';
      }
      final top = active
          .take(3)
          .map((t) {
            final due = t.dueDate != null
                ? AppStrings.formatDate(t.dueDate!)
                : 'No due date';
            return '• ${t.title} ($due)';
          })
          .join('\n');
      return 'You have ${active.length} active task(s). Earliest:\n$top';
    }

    if (q.contains('spend') ||
        q.contains('expense') ||
        q.contains('gastos') ||
        q.contains('money') ||
        q.contains('peso') ||
        q.contains('pera') ||
        q.contains('budget')) {
      int exp = 0;
      int inc = 0;
      for (final t in transactions) {
        if (t.type == TransactionType.expense) exp += t.amountCentavos;
        if (t.type == TransactionType.income) inc += t.amountCentavos;
      }
      return 'Local ledger totals: Income ${AppStrings.formatPhpFromCentavos(inc)}, '
          'Expenses ${AppStrings.formatPhpFromCentavos(exp)} across ${transactions.length} record(s).';
    }

    if (q.contains('class') ||
        q.contains('sched') ||
        q.contains('klase') ||
        q.contains('pasok')) {
      if (schedules.isEmpty) {
        return 'No schedule entries are currently saved in your timetable.';
      }
      final list = schedules
          .take(4)
          .map((s) => '• ${s.title} (Day ${s.dayOfWeek})')
          .join('\n');
      return 'Found ${schedules.length} schedule block(s):\n$list';
    }

    return 'I only answer from your local stored data (tasks, schedule, and peso ledger) and cannot invent external facts. Try asking: "What are my upcoming deadlines?", "How much did I spend?", or "Show my classes".';
  }
}
