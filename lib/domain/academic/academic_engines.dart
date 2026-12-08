import '../models/app_models.dart';

class PriorityAssessment {
  const PriorityAssessment({
    required this.score,
    required this.effectivePriority,
    required this.rationale,
    required this.isOverridden,
  });

  final int score; // 0..100
  final TaskPriority effectivePriority;
  final String rationale;
  final bool isOverridden;
}

/// Explainable urgency + importance scoring engine (#13).
class SmartPriorityEngine {
  const SmartPriorityEngine._();

  static PriorityAssessment evaluate(TaskModel task, {DateTime? now}) {
    if (task.status == TaskStatus.completed ||
        task.status == TaskStatus.archived ||
        task.status == TaskStatus.trashed) {
      return PriorityAssessment(
        score: 0,
        effectivePriority: task.manualPriorityOverride ?? TaskPriority.low,
        rationale: 'Inactive (${task.status.name})',
        isOverridden: task.manualPriorityOverride != null,
      );
    }

    final reference = now ?? DateTime.now();
    int score = (task.importanceWeight.clamp(1, 5)) * 10; // 10..50
    final reasons = <String>[
      'Importance ${task.importanceWeight}/5 (+${score}pt)',
    ];

    if (task.dueDate != null) {
      final dueLocal = task.dueDate!.toLocal();
      final minutes = dueLocal.difference(reference).inMinutes;
      final hours = dueLocal.difference(reference).inHours;
      if (minutes < 0) {
        score += 45;
        reasons.add('Overdue (+45pt)');
      } else if (hours <= 24) {
        score += 40;
        reasons.add('Due within 24h (+40pt)');
      } else if (hours <= 72) {
        score += 28;
        reasons.add('Due within 3 days (+28pt)');
      } else if (hours <= 168) {
        score += 15;
        reasons.add('Due within 7 days (+15pt)');
      } else {
        score += 5;
        reasons.add('Upcoming (+5pt)');
      }
    } else {
      reasons.add('No due date (+0pt)');
    }

    if (task.estimatedMinutes >= 180) {
      score += 5;
      reasons.add('Heavy workload >=3h (+5pt)');
    }

    final clamped = score.clamp(0, 100);
    final computed = clamped >= 75
        ? TaskPriority.critical
        : clamped >= 55
        ? TaskPriority.high
        : clamped >= 30
        ? TaskPriority.medium
        : TaskPriority.low;

    final overridden = task.manualPriorityOverride != null;
    final effective = task.manualPriorityOverride ?? computed;
    final effectiveScore = switch (task.manualPriorityOverride) {
      TaskPriority.critical => 95,
      TaskPriority.high => 70,
      TaskPriority.medium => 45,
      TaskPriority.low => 15,
      null => clamped,
    };
    if (overridden) {
      reasons.add('Manual override: ${effective.name.toUpperCase()}');
    }

    return PriorityAssessment(
      score: effectiveScore,
      effectivePriority: effective,
      rationale: reasons.join(' · '),
      isOverridden: overridden,
    );
  }
}

/// Editable task decomposition templates (#14).
class TaskBreakTemplates {
  const TaskBreakTemplates._();

  static const Map<String, List<String>> templates = {
    'Essay / Reflection': [
      'Clarify prompt & thesis statement',
      'Gather 3 credible references',
      'Draft outline & key arguments',
      'Write full draft',
      'Proofread, cite & submit',
    ],
    'Research Paper': [
      'Define research question & scope',
      'Review related literature',
      'Collect & verify data/sources',
      'Write methodology & results',
      'Format citations & final review',
    ],
    'Lab Report': [
      'Review experiment objectives & data',
      'Compute measurements & tables',
      'Write analysis & error discussion',
      'Summarize conclusion & proofread',
    ],
    'Group Project': [
      'Confirm member roles & timeline',
      'Complete assigned section',
      'Merge & check consistency',
      'Rehearse presentation / export PDF',
    ],
    'Exam Prep': [
      'List exam coverage topics',
      'Create summary reviewer notes',
      'Drill flashcards & weak concepts',
      'Take timed practice quiz',
    ],
  };
}

class ScheduleConflict {
  const ScheduleConflict({
    required this.first,
    required this.second,
    required this.overlapMinutes,
  });

  final ScheduleEntryModel first;
  final ScheduleEntryModel second;
  final int overlapMinutes;
}

/// Detects overlapping classes, exams, or meetings (#31).
class SmartConflictDetector {
  const SmartConflictDetector._();

  static List<ScheduleConflict> detect(
    List<ScheduleEntryModel> entries, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final todayStart = DateTime(ref.year, ref.month, ref.day);
    final active = entries.where((e) {
      if (e.specificDate == null) return true;
      final d = e.specificDate!.toLocal();
      return !DateTime(d.year, d.month, d.day).isBefore(todayStart);
    }).toList();

    final conflicts = <ScheduleConflict>[];
    for (int i = 0; i < active.length; i++) {
      for (int j = i + 1; j < active.length; j++) {
        final a = active[i];
        final b = active[j];
        if (a.dayOfWeek != b.dayOfWeek) continue;
        if (a.specificDate != null && b.specificDate != null) {
          final ad = a.specificDate!.toLocal();
          final bd = b.specificDate!.toLocal();
          if (ad.year != bd.year || ad.month != bd.month || ad.day != bd.day) {
            continue;
          }
        }
        final start = a.startMinutes > b.startMinutes
            ? a.startMinutes
            : b.startMinutes;
        final end = a.endMinutes < b.endMinutes ? a.endMinutes : b.endMinutes;
        if (end > start) {
          conflicts.add(
            ScheduleConflict(first: a, second: b, overlapMinutes: end - start),
          );
        }
      }
    }
    return conflicts;
  }
}

class FreeSlot {
  const FreeSlot({
    required this.dayOfWeek,
    required this.startMinutes,
    required this.endMinutes,
  });

  final int dayOfWeek;
  final int startMinutes;
  final int endMinutes;

  int get durationMinutes => endMinutes - startMinutes;
}

/// Finds realistic free study slots while protecting sleep/rest hours (#29).
class FreeTimePlanner {
  const FreeTimePlanner._();

  static List<FreeSlot> findSlots({
    required int dayOfWeek,
    required List<ScheduleEntryModel> schedule,
    DateTime? targetDate,
    int wakeMinutes = 7 * 60,
    int sleepMinutes = 22 * 60,
    int minSlotMinutes = 30,
  }) {
    final dayBlocks =
        schedule
            .where((e) {
              if (e.specificDate != null) {
                if (targetDate == null) return false;
                final ed = e.specificDate!.toLocal();
                return ed.year == targetDate.year &&
                    ed.month == targetDate.month &&
                    ed.day == targetDate.day;
              }
              return e.dayOfWeek == dayOfWeek;
            })
            .map(
              (e) => (
                start: e.startMinutes.clamp(wakeMinutes, sleepMinutes),
                end: e.endMinutes.clamp(wakeMinutes, sleepMinutes),
              ),
            )
            .where((b) => b.end > b.start)
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));

    final slots = <FreeSlot>[];
    int cursor = wakeMinutes;
    for (final b in dayBlocks) {
      if (b.start - cursor >= minSlotMinutes) {
        slots.add(
          FreeSlot(
            dayOfWeek: dayOfWeek,
            startMinutes: cursor,
            endMinutes: b.start,
          ),
        );
      }
      if (b.end > cursor) cursor = b.end;
    }
    if (sleepMinutes - cursor >= minSlotMinutes) {
      slots.add(
        FreeSlot(
          dayOfWeek: dayOfWeek,
          startMinutes: cursor,
          endMinutes: sleepMinutes,
        ),
      );
    }
    return slots;
  }
}

/// Proposes lighter alternative due dates for overdue or overloaded tasks (#15).
class SmartRescheduleEngine {
  const SmartRescheduleEngine._();

  static List<DateTime> proposeDates({
    required TaskModel task,
    required List<TaskModel> existingTasks,
    DateTime? fromDate,
    int count = 3,
  }) {
    final start = (fromDate ?? DateTime.now()).add(const Duration(days: 1));
    final proposals = <DateTime>[];
    for (int offset = 0; offset < 14 && proposals.length < count; offset++) {
      final dueLocal = task.dueDate?.toLocal();
      final candidate = DateTime(
        start.year,
        start.month,
        start.day + offset,
        dueLocal?.hour ?? 17,
        dueLocal?.minute ?? 0,
      );
      final dayTaskCount = existingTasks.where((t) {
        if (t.id == task.id || t.dueDate == null) return false;
        if (t.status == TaskStatus.completed ||
            t.status == TaskStatus.archived ||
            t.status == TaskStatus.trashed) {
          return false;
        }
        final d = t.dueDate!.toLocal();
        return d.year == candidate.year &&
            d.month == candidate.month &&
            d.day == candidate.day;
      }).length;
      if (dayTaskCount <= 2) {
        proposals.add(candidate);
      }
    }
    if (proposals.isEmpty) {
      proposals.add(start);
    }
    return proposals;
  }
}

/// SM-2 spaced repetition algorithm (#37).
class Sm2FlashcardEngine {
  const Sm2FlashcardEngine._();

  /// Quality: 0 (Again), 3 (Hard), 4 (Good), 5 (Easy)
  static FlashcardModel review(
    FlashcardModel card,
    int quality, {
    DateTime? now,
  }) {
    final q = quality.clamp(0, 5);
    final timestamp = now ?? DateTime.now().toUtc();
    int reps = card.repetitions;
    int interval = card.intervalDays;
    double ease = card.easeFactor;

    if (q < 3) {
      reps = 0;
      interval = 1;
    } else {
      if (reps == 0) {
        interval = 1;
      } else if (reps == 1) {
        interval = 6;
      } else {
        interval = (interval * ease).round().clamp(1, 365);
      }
      reps += 1;
    }

    ease = ease + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02));
    if (ease < 1.3) ease = 1.3;

    return FlashcardModel(
      id: card.id,
      deckTitle: card.deckTitle,
      front: card.front,
      back: card.back,
      intervalDays: interval,
      easeFactor: double.parse(ease.toStringAsFixed(2)),
      repetitions: reps,
      nextReviewAt: q < 3 ? timestamp : timestamp.add(Duration(days: interval)),
    );
  }
}

class GradeSummary {
  const GradeSummary({
    required this.totalWeightPercent,
    required this.scoredWeightPercent,
    required this.earnedWeightedPoints,
    required this.currentAveragePercent,
    required this.isWeightValid,
  });

  final double totalWeightPercent;
  final double scoredWeightPercent;
  final double earnedWeightedPoints;
  final double? currentAveragePercent;
  final bool isWeightValid;
}

/// Deterministic weighted grade tracker & unofficial target simulator (#39, #40).
class GradeCalculator {
  const GradeCalculator._();

  static GradeSummary compute(List<GradeComponentModel> items) {
    double totalWeight = 0;
    double scoredWeight = 0;
    double earned = 0;
    for (final item in items) {
      totalWeight += item.weightPercent;
      if (item.scorePercent != null) {
        scoredWeight += item.weightPercent;
        earned += (item.scorePercent! * item.weightPercent) / 100.0;
      }
    }
    final isValid = (totalWeight - 100.0).abs() <= 0.01;
    final avg = scoredWeight > 0 ? (earned / scoredWeight) * 100.0 : null;
    return GradeSummary(
      totalWeightPercent: totalWeight,
      scoredWeightPercent: scoredWeight,
      earnedWeightedPoints: earned,
      currentAveragePercent: avg,
      isWeightValid: isValid,
    );
  }

  /// Returns required average score on remaining ungraded weight to hit target.
  static double? requiredRemainingScore({
    required List<GradeComponentModel> items,
    required double targetFinalPercent,
  }) {
    final summary = compute(items);
    final remainingWeight = 100.0 - summary.scoredWeightPercent;
    if (remainingWeight <= 0.01) return null;
    final neededPoints = targetFinalPercent - summary.earnedWeightedPoints;
    return (neededPoints / remainingWeight) * 100.0;
  }
}
