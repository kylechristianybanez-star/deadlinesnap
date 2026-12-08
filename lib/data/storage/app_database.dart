/// Canonical storage collections across SQLite (Android/VM) and IndexedDB (Web).
class StorageStores {
  const StorageStores._();

  static const String preferences = 'preferences';
  static const String semesters = 'semesters';
  static const String subjects = 'subjects';
  static const String tasks = 'tasks';
  static const String taskHistory = 'task_history';
  static const String schedules = 'schedules';
  static const String announcements = 'announcements';
  static const String transactions = 'transactions';
  static const String budgets = 'budgets';
  static const String recurringExpenses = 'recurring_expenses';
  static const String savingsGoals = 'savings_goals';
  static const String notes = 'notes';
  static const String reviewers = 'reviewers';
  static const String quizzes = 'quizzes';
  static const String quizAttempts = 'quiz_attempts';
  static const String flashcards = 'flashcards';
  static const String grades = 'grades';
  static const String focusSessions = 'focus_sessions';
  static const String documents = 'documents';
  static const String calcHistory = 'calc_history';
  static const String groups = 'groups';
  static const String syncOutbox = 'sync_outbox';
  static const String tombstones = 'tombstones';
  // Added in Schema v2
  static const String aiCache = 'ai_cache';
  static const String notificationLogs = 'notification_logs';

  static const List<String> v1Stores = [
    preferences,
    semesters,
    subjects,
    tasks,
    taskHistory,
    schedules,
    announcements,
    transactions,
    budgets,
    recurringExpenses,
    savingsGoals,
    notes,
    reviewers,
    quizzes,
    quizAttempts,
    flashcards,
    grades,
    focusSessions,
    documents,
    calcHistory,
    groups,
    syncOutbox,
    tombstones,
  ];

  static const List<String> allStores = [
    ...v1Stores,
    aiCache,
    notificationLogs,
  ];

  static const Set<String> searchableStores = {
    tasks,
    subjects,
    semesters,
    schedules,
    announcements,
    notes,
    flashcards,
    reviewers,
    grades,
    transactions,
    savingsGoals,
    groups,
    taskHistory,
    recurringExpenses,
    calcHistory,
  };
}

class SearchHit {
  const SearchHit({
    required this.store,
    required this.id,
    required this.title,
    required this.snippet,
  });

  final String store;
  final String id;
  final String title;
  final String snippet;
}

abstract class AppDatabaseTx {
  Future<void> putRecord(
    String store,
    String id,
    Map<String, dynamic> data, {
    String? searchText,
  });

  Future<Map<String, dynamic>?> getRecord(String store, String id);
  Future<List<Map<String, dynamic>>> listRecords(String store);
  Future<void> deleteRecord(String store, String id);
  Future<void> clearStore(String store);
}

abstract class AppDatabase implements AppDatabaseTx {
  static const int currentVersion = 2;

  int get schemaVersion;
  bool get isInitialized;

  Future<void> init({int? targetVersion});
  Future<void> runInTransaction(Future<void> Function(AppDatabaseTx tx) action);
  Future<List<SearchHit>> searchAll(String query);
  Future<Map<String, dynamic>> exportBackup();
  Future<void> importBackup(Map<String, dynamic> backup);
  Future<void> clearAllData();
  Future<void> close();
}
