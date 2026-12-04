import 'package:deadlinesnap/data/repositories/app_repositories.dart';
import 'package:deadlinesnap/data/storage/app_database.dart';
import 'package:deadlinesnap/domain/academic/academic_engines.dart';
import 'package:deadlinesnap/domain/models/app_models.dart';
import 'package:deadlinesnap/features/academic/tasks_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'test_helpers.dart';

void main() {
  group('Academic, Schedule & Learning Domain Engines', () {
    test('SmartPriority scores overdue higher and honors manual override', () {
      final now = DateTime(2026, 12, 4, 10, 0);
      final overdue = TaskModel(
        id: 't1',
        title: 'Late Lab',
        dueDate: now.subtract(const Duration(hours: 2)),
        importanceWeight: 4,
        createdAt: now,
        updatedAt: now,
      );
      final upcoming = TaskModel(
        id: 't2',
        title: 'Next Week Reading',
        dueDate: now.add(const Duration(days: 6)),
        importanceWeight: 2,
        createdAt: now,
        updatedAt: now,
      );

      final a1 = SmartPriorityEngine.evaluate(overdue, now: now);
      final a2 = SmartPriorityEngine.evaluate(upcoming, now: now);
      expect(a1.score, greaterThan(a2.score));
      expect(a1.effectivePriority, TaskPriority.critical);

      final overridden = overdue.copyWith(
        manualPriorityOverride: TaskPriority.low,
      );
      final a3 = SmartPriorityEngine.evaluate(overridden, now: now);
      expect(a3.effectivePriority, TaskPriority.low);
      expect(a3.isOverridden, isTrue);
    });

    test(
      'SmartConflictDetector & FreeTimePlanner compute accurate overlaps/slots',
      () {
        final now = DateTime.now();
        final entries = [
          ScheduleEntryModel(
            id: 's1',
            title: 'CS 101',
            dayOfWeek: 1,
            startMinutes: 8 * 60,
            endMinutes: 10 * 60,
            updatedAt: now,
          ),
          ScheduleEntryModel(
            id: 's2',
            title: 'Math 21',
            dayOfWeek: 1,
            startMinutes: 9 * 60 + 30,
            endMinutes: 11 * 60,
            updatedAt: now,
          ),
        ];
        final conflicts = SmartConflictDetector.detect(entries);
        expect(conflicts.length, 1);
        expect(conflicts.first.overlapMinutes, 30);

        final slots = FreeTimePlanner.findSlots(
          dayOfWeek: 1,
          schedule: entries,
        );
        expect(slots.first.startMinutes, 7 * 60);
        expect(slots.first.endMinutes, 8 * 60);
        expect(slots.last.startMinutes, 11 * 60);
        expect(slots.last.endMinutes, 22 * 60);
      },
    );

    test(
      'SM-2 Flashcards advance interval on Good/Easy and reset on Again',
      () {
        final now = DateTime.utc(2026, 12, 4);
        final card = FlashcardModel(
          id: 'f1',
          deckTitle: 'Bio',
          front: 'ATP',
          back: 'Energy currency',
          nextReviewAt: now,
        );

        final r1 = Sm2FlashcardEngine.review(card, 4, now: now);
        expect(r1.repetitions, 1);
        expect(r1.intervalDays, 1);

        final r2 = Sm2FlashcardEngine.review(r1, 4, now: now);
        expect(r2.repetitions, 2);
        expect(r2.intervalDays, 6);

        final failed = Sm2FlashcardEngine.review(r2, 0, now: now);
        expect(failed.repetitions, 0);
        expect(failed.intervalDays, 1);
      },
    );

    test(
      'GradeCalculator validates 100% weight and estimates target grade',
      () {
        const items = [
          GradeComponentModel(
            id: 'g1',
            subjectId: 's1',
            name: 'Midterm',
            weightPercent: 50,
            scorePercent: 80,
          ),
          GradeComponentModel(
            id: 'g2',
            subjectId: 's1',
            name: 'Finals',
            weightPercent: 50,
            scorePercent: null,
          ),
        ];
        final summary = GradeCalculator.compute(items);
        expect(summary.isWeightValid, isTrue);
        expect(summary.currentAveragePercent, closeTo(80.0, 0.01));

        final needed = GradeCalculator.requiredRemainingScore(
          items: items,
          targetFinalPercent: 85.0,
        );
        expect(needed, closeTo(90.0, 0.01));
      },
    );
  });

  group('Academic Widget Flows', () {
    testWidgets('TasksScreen lists tasks and toggles completion', (
      tester,
    ) async {
      final db = InMemoryAppDatabase();
      await db.init();
      final now = DateTime.now().toUtc();
      await db.putRecord(
        StorageStores.tasks,
        'task-1',
        TaskModel(
          id: 'task-1',
          title: 'Submit Thesis Draft',
          dueDate: now.add(const Duration(days: 1)),
          importanceWeight: 5,
          createdAt: now,
          updatedAt: now,
        ).toJson(),
      );

      final container = ProviderContainer(
        overrides: [appDatabaseProvider.overrideWithValue(db)],
      );
      await container.read(tasksProvider.notifier).load();

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: TasksScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Submit Thesis Draft'), findsOneWidget);
      await tester.tap(find.byTooltip('Mark complete'));
      await tester.pumpAndSettle();

      expect(container.read(tasksProvider).first.status, TaskStatus.completed);
      await db.close();
      container.dispose();
    });
  });
}
