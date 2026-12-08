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
    this.suggestedEventKind,
    this.detectedTimeMinutes,
  });

  final String suggestedTitle;
  final List<DateTime> detectedDates;
  final bool hasAmbiguousDate;
  final List<int> detectedAmountsCentavos;
  final List<String> requirements;
  final bool isCancellation;
  final String confidenceLabel;
  final String? suggestedEventKind; // exam, quiz, event
  final int? detectedTimeMinutes;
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

  static DateTime? _validLocalDateTime(
    int year,
    int month,
    int day,
    int hour,
    int minute,
  ) {
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final dt = DateTime(year, month, day, hour, minute);
    if (dt.year != year || dt.month != month || dt.day != day) return null;
    return dt;
  }

  static int? _parseClockMinutes(String lower) {
    final amPm = RegExp(
      r'\b(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b',
    ).firstMatch(lower);
    if (amPm != null) {
      final rawH = int.parse(amPm.group(1)!);
      final m = int.tryParse(amPm.group(2) ?? '0') ?? 0;
      if (rawH >= 1 && rawH <= 12 && m >= 0 && m < 60) {
        final isPm = amPm.group(3) == 'pm';
        final h24 = (rawH % 12) + (isPm ? 12 : 0);
        return h24 * 60 + m;
      }
    }
    final mil = RegExp(r'\b([01]?\d|2[0-3]):([0-5]\d)\b').firstMatch(lower);
    if (mil != null) {
      final h = int.parse(mil.group(1)!);
      final m = int.parse(mil.group(2)!);
      return h * 60 + m;
    }
    return null;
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

    final timeMinutes = _parseClockMinutes(lower);
    final defHour = timeMinutes != null ? timeMinutes ~/ 60 : 17;
    final defMin = timeMinutes != null ? timeMinutes % 60 : 0;

    final dates = <DateTime>[];
    bool ambiguous = false;

    // Relative EN / FIL tokens
    if (lower.contains('today') || lower.contains('ngayon')) {
      dates.add(DateTime(ref.year, ref.month, ref.day, defHour, defMin));
    }
    if (lower.contains('tomorrow') || lower.contains('bukas')) {
      final d = ref.add(const Duration(days: 1));
      dates.add(DateTime(d.year, d.month, d.day, defHour, defMin));
    }
    final hasNextWeek =
        lower.contains('next week') || lower.contains('susunod na linggo');
    if (hasNextWeek) {
      final d = ref.add(const Duration(days: 7));
      dates.add(DateTime(d.year, d.month, d.day, defHour, defMin));
    }

    // Weekday tokens (avoid double-matching 'linggo' inside 'susunod na linggo')
    final weekdayText = lower.replaceAll('susunod na linggo', '');
    for (final entry in _weekdayTokens.entries) {
      if (RegExp('\\b${entry.key}\\b').hasMatch(weekdayText)) {
        int diff = (entry.value - ref.weekday) % 7;
        if (diff == 0) diff = 7;
        final d = ref.add(Duration(days: diff));
        dates.add(DateTime(d.year, d.month, d.day, defHour, defMin));
      }
    }

    // Named Month + Day (e.g., "Dec 12", "Disyembre 15, 2026")
    final monthPattern = RegExp(
      '\\b(${_monthTokens.keys.join('|')})\\s+(\\d{1,2})(?:,?\\s+(\\d{4}))?\\b',
    );
    for (final m in monthPattern.allMatches(lower)) {
      final month = _monthTokens[m.group(1)!]!;
      final day = int.parse(m.group(2)!);
      final hasExplicitYear = m.group(3) != null;
      var year = hasExplicitYear ? int.parse(m.group(3)!) : ref.year;
      var dt = _validLocalDateTime(year, month, day, defHour, defMin);
      if (dt != null && !hasExplicitYear) {
        final ageDays = ref.difference(dt).inDays;
        if (ageDays > 30) {
          dt = _validLocalDateTime(year + 1, month, day, defHour, defMin) ?? dt;
        }
      }
      if (dt != null) dates.add(dt);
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
      DateTime? dt;
      if (first >= 1 && first <= 12 && second >= 1 && second <= 31) {
        if (second <= 12 && first != second) {
          ambiguous = true;
        }
        dt = _validLocalDateTime(year, first, second, defHour, defMin);
      } else if (first > 12 && first <= 31 && second >= 1 && second <= 12) {
        dt = _validLocalDateTime(year, second, first, defHour, defMin);
      }
      if (dt != null) dates.add(dt);
    }

    // PHP amounts: ₱150.00, PHP 250, P100 (require word boundary before php/p), or "Total 245.50"
    final amounts = <int>[];
    final amtPattern = RegExp(
      r'(?:₱|\bphp\b|\bp)(?:\s*)([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?\b',
      caseSensitive: false,
    );
    for (final m in amtPattern.allMatches(rawText)) {
      final whole = m.group(1)!.replaceAll(',', '');
      final dec = m.group(2);
      final full = dec != null ? '$whole.$dec' : whole;
      final parsed = Money.tryParse(full);
      if (parsed != null && parsed.centavos > 0) {
        amounts.add(parsed.centavos);
      }
    }
    if (amounts.isEmpty) {
      final receiptTotalPattern = RegExp(
        r'\b(?:total|amount\s*due|grand\s*total|subtotal|paid)\b[^\d\n₱]{0,12}(?:₱|\bphp\b)?\s*([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?\b',
        caseSensitive: false,
      );
      for (final m in receiptTotalPattern.allMatches(rawText)) {
        final whole = m.group(1)!.replaceAll(',', '');
        final dec = m.group(2);
        // Ignore bare >=6-digit integers with no decimal (ref numbers/OTPs)
        if (dec == null && whole.length >= 6) continue;
        final full = dec != null ? '$whole.$dec' : whole;
        final parsed = Money.tryParse(full);
        if (parsed != null && parsed.centavos > 0) {
          amounts.add(parsed.centavos);
        }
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

    String? eventKind;
    if (RegExp(r'\b(exam|midterm|finals|prelim|practical)\b').hasMatch(lower)) {
      eventKind = 'exam';
    } else if (RegExp(r'\b(quiz|quizes|quizzes)\b').hasMatch(lower)) {
      eventKind = 'quiz';
    } else if (RegExp(
      r'\b(event|seminar|webinar|assembly|orientation|program)\b',
    ).hasMatch(lower)) {
      eventKind = 'event';
    }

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
      suggestedEventKind: eventKind,
      detectedTimeMinutes: timeMinutes,
    );
  }

  /// #47 Parse Taglish/EN spoken finance draft like "Gumastos ng 120 sa lunch" or "Received 1,500 allowance".
  static ({String title, int? centavos, TransactionType type, String category})
  parseVoiceFinanceDraft(String spoken) {
    final lower = spoken.toLowerCase();
    final isIncome =
        lower.contains('baon') ||
        lower.contains('allowance') ||
        lower.contains('income') ||
        lower.contains('natanggap') ||
        lower.contains('received') ||
        lower.contains('earned') ||
        lower.contains('stipend') ||
        lower.contains('scholarship') ||
        lower.contains('refund') ||
        lower.contains('gift') ||
        lower.contains('sweldo') ||
        lower.contains('sahod') ||
        lower.contains('bigay') ||
        lower.contains('padala');

    // Prefer amounts anchored by currency/preposition keywords; support valid 1,500.50 commas.
    int? centavos;
    final preferredAmt = RegExp(
      r'(?:₱|\bphp|\bng|\bfor|\bworth|\bcost|\bsa)\s*(?:₱|\bphp)?\s*([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?\b',
      caseSensitive: false,
    ).firstMatch(spoken);
    final trailingPeso = RegExp(
      r'\b([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?\s*(?:pesos?|php)\b',
      caseSensitive: false,
    ).firstMatch(spoken);
    final anyAmt = RegExp(
      r'\b([0-9]{1,3}(?:,[0-9]{3})+|[0-9]+)(?:\.([0-9]{1,2}))?\b',
    ).allMatches(spoken).toList();

    final picked =
        preferredAmt ?? trailingPeso ?? (anyAmt.isNotEmpty ? anyAmt.last : null);
    if (picked != null) {
      final whole = picked.group(1)!.replaceAll(',', '');
      final dec = picked.group(2);
      final normalized = dec != null ? '$whole.$dec' : whole;
      centavos = Money.tryParse(normalized)?.centavos;
    }

    String category = isIncome ? 'Allowance' : 'Other';
    if (!isIncome) {
      if (lower.contains('jeep') ||
          lower.contains('fare') ||
          lower.contains('pamasahe') ||
          lower.contains('tricycle') ||
          lower.contains('grab') ||
          lower.contains('mrt') ||
          lower.contains('lrt')) {
        category = 'Transport';
      } else if (lower.contains('lunch') ||
          lower.contains('dinner') ||
          lower.contains('breakfast') ||
          lower.contains('food') ||
          lower.contains('kain') ||
          lower.contains('merienda') ||
          lower.contains('canteen') ||
          lower.contains('coffee')) {
        category = 'Food';
      } else if (lower.contains('print') ||
          lower.contains('book') ||
          lower.contains('school') ||
          lower.contains('papel') ||
          lower.contains('tuition') ||
          lower.contains('notebook')) {
        category = 'School';
      } else if (lower.contains('load') ||
          lower.contains('wifi') ||
          lower.contains('data') ||
          lower.contains('bill')) {
        category = 'Utilities';
      }
    } else {
      if (lower.contains('stipend') || lower.contains('scholarship')) {
        category = 'Stipend';
      }
    }

    return (
      title: spoken.trim().isEmpty ? 'Voice Draft' : spoken.trim(),
      centavos: centavos,
      type: isIncome ? TransactionType.income : TransactionType.expense,
      category: category,
    );
  }

  static const Set<String> _stopWords = {
    'the',
    'and',
    'for',
    'with',
    'this',
    'that',
    'from',
    'into',
    'onto',
    'ang',
    'mga',
    'para',
    'due',
    'task',
    'class',
    'Submit',
    'submit',
  };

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
      if (t.status == TaskStatus.completed ||
          t.status == TaskStatus.archived ||
          t.status == TaskStatus.trashed) {
        continue;
      }
      final keywords = t.title
          .toLowerCase()
          .split(RegExp(r'\s+'))
          .map((w) => w.replaceAll(RegExp(r'[^\w]'), ''))
          .where((w) => w.length >= 3 && !_stopWords.contains(w));
      final matched = keywords.any(
        (kw) => RegExp('\\b${RegExp.escape(kw)}\\b').hasMatch(lower),
      );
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

  static String _fmtMin(int mins) {
    final h24 = (mins ~/ 60) % 24;
    final m = mins % 60;
    final suffix = h24 >= 12 ? 'PM' : 'AM';
    final h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
    return '$h12:${m.toString().padLeft(2, '0')} $suffix';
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
      return 'Ask me about your stored deadlines, exams, classes, or peso expenses.';
    }

    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);

    if (q.contains('exam') ||
        q.contains('quiz') ||
        q.contains('midterm') ||
        q.contains('final') ||
        q.contains('event') ||
        q.contains('meeting') ||
        q.contains('calendar')) {
      final thisWeekOnly = q.contains('week') || q.contains('linggo');
      final horizon = todayStart.add(const Duration(days: 7));
      final matches =
          schedules.where((s) {
            final isEventKind =
                s.kind == 'exam' ||
                s.kind == 'quiz' ||
                s.kind == 'event' ||
                s.kind == 'group_meeting';
            if (!isEventKind) return false;
            if (s.specificDate != null) {
              final d = s.specificDate!.toLocal();
              final dOnly = DateTime(d.year, d.month, d.day);
              if (dOnly.isBefore(todayStart)) return false;
              if (thisWeekOnly && dOnly.isAfter(horizon)) return false;
            }
            return true;
          }).toList()..sort((a, b) {
            if (a.specificDate == null && b.specificDate == null) return 0;
            if (a.specificDate == null) return 1;
            if (b.specificDate == null) return -1;
            return a.specificDate!.compareTo(b.specificDate!);
          });

      if (matches.isEmpty) {
        return thisWeekOnly
            ? 'No upcoming exams, quizzes, or events found in your calendar this week.'
            : 'No upcoming exams, quizzes, or events found in your calendar.';
      }
      final list = matches
          .take(5)
          .map((s) {
            final when = s.specificDate != null
                ? AppStrings.formatDate(s.specificDate!)
                : 'Weekly ${_dayShort(s.dayOfWeek)}';
            return '• [${s.kind.toUpperCase()}] ${s.title} ($when · ${_fmtMin(s.startMinutes)}–${_fmtMin(s.endMinutes)})';
          })
          .join('\n');
      return 'Found ${matches.length} upcoming calendar item(s):\n$list';
    }

    if (q.contains('overdue') || q.contains('late') || q.contains('lagpas')) {
      final overdue =
          tasks
              .where(
                (t) =>
                    (t.status == TaskStatus.todo ||
                        t.status == TaskStatus.inProgress) &&
                    t.dueDate != null &&
                    t.dueDate!.toLocal().isBefore(now),
              )
              .toList()
            ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
      if (overdue.isEmpty) {
        return 'Great news — you have 0 overdue tasks right now.';
      }
      final list = overdue
          .take(5)
          .map((t) => '• ${t.title} (Due ${AppStrings.formatDate(t.dueDate!)})')
          .join('\n');
      return 'You have ${overdue.length} overdue task(s):\n$list';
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
          .take(4)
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
        q.contains('spent') ||
        q.contains('expense') ||
        q.contains('gastos') ||
        q.contains('money') ||
        q.contains('peso') ||
        q.contains('pera') ||
        q.contains('budget')) {
      String scopeLabel = 'all-time';
      List<LedgerTransactionModel> scoped = transactions;
      if (q.contains('today') || q.contains('ngayon')) {
        scopeLabel = 'today';
        scoped = transactions
            .where((t) => !t.occurredAt.toLocal().isBefore(todayStart))
            .toList();
      } else if (q.contains('week') || q.contains('linggo')) {
        scopeLabel = 'this week';
        final weekStart = todayStart.subtract(Duration(days: now.weekday - 1));
        scoped = transactions
            .where((t) => !t.occurredAt.toLocal().isBefore(weekStart))
            .toList();
      } else if (q.contains('month') || q.contains('buwan')) {
        scopeLabel = 'this month';
        scoped = transactions.where((t) {
          final l = t.occurredAt.toLocal();
          return l.year == now.year && l.month == now.month;
        }).toList();
      }
      int exp = 0;
      int inc = 0;
      for (final t in scoped) {
        if (t.type == TransactionType.expense) exp += t.amountCentavos;
        if (t.type == TransactionType.income) inc += t.amountCentavos;
      }
      return 'Local ledger totals ($scopeLabel): Income ${AppStrings.formatPhpFromCentavos(inc)}, '
          'Expenses ${AppStrings.formatPhpFromCentavos(exp)} across ${scoped.length} record(s).';
    }

    if (q.contains('class') ||
        q.contains('sched') ||
        q.contains('klase') ||
        q.contains('pasok')) {
      final activeSched = schedules.where((s) {
        if (s.specificDate == null) return true;
        final d = s.specificDate!.toLocal();
        return !DateTime(d.year, d.month, d.day).isBefore(todayStart);
      }).toList();
      if (activeSched.isEmpty) {
        return 'No schedule entries are currently saved in your timetable.';
      }
      final list = activeSched
          .take(5)
          .map((s) {
            final when = s.specificDate != null
                ? AppStrings.formatDate(s.specificDate!)
                : _dayShort(s.dayOfWeek);
            return '• ${s.title} ($when · ${_fmtMin(s.startMinutes)}–${_fmtMin(s.endMinutes)})';
          })
          .join('\n');
      return 'Found ${activeSched.length} schedule block(s):\n$list';
    }

    return 'I only answer from your local stored data (tasks, exams/classes, and peso ledger) and cannot invent external facts. Try asking: "What are my upcoming deadlines?", "What exams do I have this week?", "What tasks are overdue?", or "How much have I spent this month?".';
  }

  static String _dayShort(int d) =>
      const ['', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.clamp(1, 7)];
}
