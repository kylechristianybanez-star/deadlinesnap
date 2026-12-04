import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../domain/models/app_models.dart';
import '../storage/app_database.dart';
import '../storage/storage_factory.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  return createPlatformDatabase();
});

class PreferencesNotifier extends StateNotifier<AppPreferences> {
  PreferencesNotifier(this._db) : super(const AppPreferences());

  final AppDatabase _db;
  static const String _prefId = 'user_preferences';

  Future<void> load() async {
    final map = await _db.getRecord(StorageStores.preferences, _prefId);
    if (map != null) {
      state = AppPreferences.fromJson(map);
    }
  }

  Future<void> update(AppPreferences next) async {
    state = next;
    await _db.putRecord(StorageStores.preferences, _prefId, next.toJson());
  }
}

final preferencesProvider =
    StateNotifierProvider<PreferencesNotifier, AppPreferences>((ref) {
      return PreferencesNotifier(ref.watch(appDatabaseProvider));
    });

/// Generic reactive repository notifier for typed local-first entities.
class EntityListNotifier<T> extends StateNotifier<List<T>> {
  EntityListNotifier({
    required this.db,
    required this.store,
    required this.fromJson,
    required this.toJson,
    required this.getId,
    required this.getSearchText,
  }) : super(const []);

  final AppDatabase db;
  final String store;
  final T Function(Map<String, dynamic>) fromJson;
  final Map<String, dynamic> Function(T) toJson;
  final String Function(T) getId;
  final String Function(T) getSearchText;

  Future<void> load() async {
    final rows = await db.listRecords(store);
    state = rows.map(fromJson).toList();
  }

  Future<void> upsert(T item) async {
    final id = getId(item);
    await db.putRecord(
      store,
      id,
      toJson(item),
      searchText: getSearchText(item),
    );
    final idx = state.indexWhere((e) => getId(e) == id);
    if (idx >= 0) {
      final copy = [...state];
      copy[idx] = item;
      state = copy;
    } else {
      state = [item, ...state];
    }
  }

  Future<void> remove(String id) async {
    await db.deleteRecord(store, id);
    state = state.where((e) => getId(e) != id).toList();
  }
}

final tasksProvider =
    StateNotifierProvider<EntityListNotifier<TaskModel>, List<TaskModel>>((
      ref,
    ) {
      return EntityListNotifier<TaskModel>(
        db: ref.watch(appDatabaseProvider),
        store: StorageStores.tasks,
        fromJson: TaskModel.fromJson,
        toJson: (t) => t.toJson(),
        getId: (t) => t.id,
        getSearchText: (t) => '${t.title} ${t.notes}',
      );
    });

final taskHistoryProvider =
    StateNotifierProvider<
      EntityListNotifier<TaskHistoryEntry>,
      List<TaskHistoryEntry>
    >((ref) {
      return EntityListNotifier<TaskHistoryEntry>(
        db: ref.watch(appDatabaseProvider),
        store: StorageStores.taskHistory,
        fromJson: TaskHistoryEntry.fromJson,
        toJson: (e) => e.toJson(),
        getId: (e) => e.id,
        getSearchText: (e) => '${e.action} ${e.taskId}',
      );
    });

final subjectsProvider =
    StateNotifierProvider<EntityListNotifier<SubjectModel>, List<SubjectModel>>(
      (ref) {
        return EntityListNotifier<SubjectModel>(
          db: ref.watch(appDatabaseProvider),
          store: StorageStores.subjects,
          fromJson: SubjectModel.fromJson,
          toJson: (s) => s.toJson(),
          getId: (s) => s.id,
          getSearchText: (s) => '${s.code} ${s.title} ${s.instructor ?? ''}',
        );
      },
    );

final semestersProvider =
    StateNotifierProvider<
      EntityListNotifier<SemesterModel>,
      List<SemesterModel>
    >((ref) {
      return EntityListNotifier<SemesterModel>(
        db: ref.watch(appDatabaseProvider),
        store: StorageStores.semesters,
        fromJson: SemesterModel.fromJson,
        toJson: (s) => s.toJson(),
        getId: (s) => s.id,
        getSearchText: (s) => s.name,
      );
    });

final schedulesProvider =
    StateNotifierProvider<
      EntityListNotifier<ScheduleEntryModel>,
      List<ScheduleEntryModel>
    >((ref) {
      return EntityListNotifier<ScheduleEntryModel>(
        db: ref.watch(appDatabaseProvider),
        store: StorageStores.schedules,
        fromJson: ScheduleEntryModel.fromJson,
        toJson: (s) => s.toJson(),
        getId: (s) => s.id,
        getSearchText: (s) => '${s.title} ${s.room} ${s.kind}',
      );
    });

final announcementsProvider =
    StateNotifierProvider<
      EntityListNotifier<AnnouncementModel>,
      List<AnnouncementModel>
    >((ref) {
      return EntityListNotifier<AnnouncementModel>(
        db: ref.watch(appDatabaseProvider),
        store: StorageStores.announcements,
        fromJson: AnnouncementModel.fromJson,
        toJson: (a) => a.toJson(),
        getId: (a) => a.id,
        getSearchText: (a) => '${a.title} ${a.rawText}',
      );
    });

final transactionsProvider =
    StateNotifierProvider<
      EntityListNotifier<LedgerTransactionModel>,
      List<LedgerTransactionModel>
    >((ref) {
      return EntityListNotifier<LedgerTransactionModel>(
        db: ref.watch(appDatabaseProvider),
        store: StorageStores.transactions,
        fromJson: LedgerTransactionModel.fromJson,
        toJson: (t) => t.toJson(),
        getId: (t) => t.id,
        getSearchText: (t) => '${t.title} ${t.category} ${t.notes}',
      );
    });

final savingsGoalsProvider =
    StateNotifierProvider<
      EntityListNotifier<SavingsGoalModel>,
      List<SavingsGoalModel>
    >((ref) {
      return EntityListNotifier<SavingsGoalModel>(
        db: ref.watch(appDatabaseProvider),
        store: StorageStores.savingsGoals,
        fromJson: SavingsGoalModel.fromJson,
        toJson: (g) => g.toJson(),
        getId: (g) => g.id,
        getSearchText: (g) => g.name,
      );
    });

final quickNotesProvider =
    StateNotifierProvider<
      EntityListNotifier<QuickNoteModel>,
      List<QuickNoteModel>
    >((ref) {
      return EntityListNotifier<QuickNoteModel>(
        db: ref.watch(appDatabaseProvider),
        store: StorageStores.notes,
        fromJson: QuickNoteModel.fromJson,
        toJson: (n) => n.toJson(),
        getId: (n) => n.id,
        getSearchText: (n) => '${n.title} ${n.content} ${n.tags.join(' ')}',
      );
    });

final flashcardsProvider =
    StateNotifierProvider<
      EntityListNotifier<FlashcardModel>,
      List<FlashcardModel>
    >((ref) {
      return EntityListNotifier<FlashcardModel>(
        db: ref.watch(appDatabaseProvider),
        store: StorageStores.flashcards,
        fromJson: FlashcardModel.fromJson,
        toJson: (f) => f.toJson(),
        getId: (f) => f.id,
        getSearchText: (f) => '${f.deckTitle} ${f.front} ${f.back}',
      );
    });

final gradesProvider =
    StateNotifierProvider<
      EntityListNotifier<GradeComponentModel>,
      List<GradeComponentModel>
    >((ref) {
      return EntityListNotifier<GradeComponentModel>(
        db: ref.watch(appDatabaseProvider),
        store: StorageStores.grades,
        fromJson: GradeComponentModel.fromJson,
        toJson: (g) => g.toJson(),
        getId: (g) => g.id,
        getSearchText: (g) => g.name,
      );
    });

const _uuid = Uuid();

Future<void> recordTaskHistory(
  WidgetRef ref,
  TaskModel task,
  String action,
) async {
  final entry = TaskHistoryEntry(
    id: _uuid.v4(),
    taskId: task.id,
    action: action,
    snapshotJson: task.toJson(),
    recordedAt: DateTime.now().toUtc(),
  );
  await ref.read(taskHistoryProvider.notifier).upsert(entry);
}
