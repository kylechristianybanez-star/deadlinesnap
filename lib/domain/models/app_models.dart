import 'package:equatable/equatable.dart';

import '../../core/l10n/app_strings.dart';

/// Exact integer-centavo Philippine Peso value object.
/// Never uses IEEE-754 floating-point for ledger storage or totals.
class Money extends Equatable implements Comparable<Money> {
  const Money(this.centavos);

  final int centavos;

  static const Money zero = Money(0);
  static const int maxCentavos = 99999999999; // ₱999,999,999.99

  /// Parses strings like "1234.50", "₱1,234.50", "50" into exact centavos.
  /// Returns null if invalid, non-finite, or exceeds precision (>2 decimals).
  static Money? tryParse(String raw) {
    final cleaned = raw
        .trim()
        .replaceAll('₱', '')
        .replaceAll('PHP', '')
        .replaceAll('php', '')
        .replaceAll(',', '')
        .replaceAll(' ', '');
    if (cleaned.isEmpty) return null;

    final match = RegExp(r'^(-?)(\d+)(?:\.(\d+))?$').firstMatch(cleaned);
    if (match == null) return null;

    final isNegative = match.group(1) == '-';
    final wholeStr = match.group(2)!;
    final fracStr = match.group(3) ?? '';
    if (fracStr.length > 2) return null;

    final whole = int.tryParse(wholeStr);
    if (whole == null) return null;
    final paddedFrac = fracStr.padRight(2, '0');
    final frac = int.tryParse(paddedFrac) ?? 0;

    final total = whole * 100 + frac;
    if (total > maxCentavos) return null;
    return Money(isNegative ? -total : total);
  }

  Money operator +(Money other) => Money(centavos + other.centavos);
  Money operator -(Money other) => Money(centavos - other.centavos);

  String format() => AppStrings.formatPhpFromCentavos(centavos);
  double toDoubleUnsafeForDisplayOnly() => centavos / 100.0;

  @override
  int compareTo(Money other) => centavos.compareTo(other.centavos);

  @override
  List<Object?> get props => [centavos];
}

enum TaskStatus { todo, inProgress, completed, archived, trashed }

enum TaskPriority { low, medium, high, critical }

enum TransactionType { expense, income, savingsTransferIn, savingsTransferOut }

enum SyncState { localOnly, pendingSync, synced, conflict }

enum AiOperationMode { smartHybrid, offlineOnly, onlinePreferred }

class AppPreferences extends Equatable {
  const AppPreferences({
    this.themeModeName = 'dark',
    this.languageCode = 'en',
    this.performanceMode = false,
    this.hapticsEnabled = true,
    this.onboardingCompleted = false,
    this.dontShowStartupSupportNotice = false,
    this.aiMode = AiOperationMode.smartHybrid,
    this.aiCloudConsent = false,
    this.preferredCloudAiProvider = 'gemini',
    this.quietHoursStart = 22,
    this.quietHoursEnd = 7,
    this.notificationsEnabled = true,
    this.cloudSyncConsent = false,
    this.voiceOnlineConsent = false,
    this.dashboardCardOrder = const [
      'academic_summary',
      'upcoming_deadlines',
      'finance_summary',
      'class_pulse',
      'savings_progress',
    ],
    this.hiddenDashboardCards = const [],
    this.favoriteToolIds = const ['1', '6', '12', '42', '68'],
  });

  final String themeModeName;
  final String languageCode;
  final bool performanceMode;
  final bool hapticsEnabled;
  final bool onboardingCompleted;
  final bool dontShowStartupSupportNotice;
  final AiOperationMode aiMode;
  final bool aiCloudConsent;
  final String preferredCloudAiProvider;
  final int quietHoursStart;
  final int quietHoursEnd;
  final bool notificationsEnabled;
  final bool cloudSyncConsent;
  final bool voiceOnlineConsent;
  final List<String> dashboardCardOrder;
  final List<String> hiddenDashboardCards;
  final List<String> favoriteToolIds;

  AppPreferences copyWith({
    String? themeModeName,
    String? languageCode,
    bool? performanceMode,
    bool? hapticsEnabled,
    bool? onboardingCompleted,
    bool? dontShowStartupSupportNotice,
    AiOperationMode? aiMode,
    bool? aiCloudConsent,
    String? preferredCloudAiProvider,
    int? quietHoursStart,
    int? quietHoursEnd,
    bool? notificationsEnabled,
    bool? cloudSyncConsent,
    bool? voiceOnlineConsent,
    List<String>? dashboardCardOrder,
    List<String>? hiddenDashboardCards,
    List<String>? favoriteToolIds,
  }) {
    return AppPreferences(
      themeModeName: themeModeName ?? this.themeModeName,
      languageCode: languageCode ?? this.languageCode,
      performanceMode: performanceMode ?? this.performanceMode,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      dontShowStartupSupportNotice:
          dontShowStartupSupportNotice ?? this.dontShowStartupSupportNotice,
      aiMode: aiMode ?? this.aiMode,
      aiCloudConsent: aiCloudConsent ?? this.aiCloudConsent,
      preferredCloudAiProvider:
          preferredCloudAiProvider ?? this.preferredCloudAiProvider,
      quietHoursStart: quietHoursStart ?? this.quietHoursStart,
      quietHoursEnd: quietHoursEnd ?? this.quietHoursEnd,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      cloudSyncConsent: cloudSyncConsent ?? this.cloudSyncConsent,
      voiceOnlineConsent: voiceOnlineConsent ?? this.voiceOnlineConsent,
      dashboardCardOrder: dashboardCardOrder ?? this.dashboardCardOrder,
      hiddenDashboardCards: hiddenDashboardCards ?? this.hiddenDashboardCards,
      favoriteToolIds: favoriteToolIds ?? this.favoriteToolIds,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': 'user_preferences',
    'themeModeName': themeModeName,
    'languageCode': languageCode,
    'performanceMode': performanceMode,
    'hapticsEnabled': hapticsEnabled,
    'onboardingCompleted': onboardingCompleted,
    'dontShowStartupSupportNotice': dontShowStartupSupportNotice,
    'aiMode': aiMode.name,
    'aiCloudConsent': aiCloudConsent,
    'preferredCloudAiProvider': preferredCloudAiProvider,
    'quietHoursStart': quietHoursStart,
    'quietHoursEnd': quietHoursEnd,
    'notificationsEnabled': notificationsEnabled,
    'cloudSyncConsent': cloudSyncConsent,
    'voiceOnlineConsent': voiceOnlineConsent,
    'dashboardCardOrder': dashboardCardOrder,
    'hiddenDashboardCards': hiddenDashboardCards,
    'favoriteToolIds': favoriteToolIds,
  };

  factory AppPreferences.fromJson(Map<String, dynamic> json) {
    return AppPreferences(
      themeModeName: json['themeModeName'] as String? ?? 'dark',
      languageCode: json['languageCode'] as String? ?? 'en',
      performanceMode: json['performanceMode'] as bool? ?? false,
      hapticsEnabled: json['hapticsEnabled'] as bool? ?? true,
      onboardingCompleted: json['onboardingCompleted'] as bool? ?? false,
      dontShowStartupSupportNotice:
          json['dontShowStartupSupportNotice'] as bool? ?? false,
      aiMode: AiOperationMode.values.firstWhere(
        (m) => m.name == json['aiMode'],
        orElse: () => AiOperationMode.smartHybrid,
      ),
      aiCloudConsent: json['aiCloudConsent'] as bool? ?? false,
      preferredCloudAiProvider:
          json['preferredCloudAiProvider'] as String? ?? 'gemini',
      quietHoursStart: (json['quietHoursStart'] as num?)?.toInt() ?? 22,
      quietHoursEnd: (json['quietHoursEnd'] as num?)?.toInt() ?? 7,
      notificationsEnabled: json['notificationsEnabled'] as bool? ?? true,
      cloudSyncConsent: json['cloudSyncConsent'] as bool? ?? false,
      voiceOnlineConsent: json['voiceOnlineConsent'] as bool? ?? false,
      dashboardCardOrder:
          (json['dashboardCardOrder'] as List?)?.cast<String>() ??
          const [
            'academic_summary',
            'upcoming_deadlines',
            'finance_summary',
            'class_pulse',
            'savings_progress',
          ],
      hiddenDashboardCards:
          (json['hiddenDashboardCards'] as List?)?.cast<String>() ?? const [],
      favoriteToolIds:
          (json['favoriteToolIds'] as List?)?.cast<String>() ??
          const ['1', '6', '12', '42', '68'],
    );
  }

  @override
  List<Object?> get props => [
    themeModeName,
    languageCode,
    performanceMode,
    hapticsEnabled,
    onboardingCompleted,
    dontShowStartupSupportNotice,
    aiMode,
    aiCloudConsent,
    preferredCloudAiProvider,
    quietHoursStart,
    quietHoursEnd,
    notificationsEnabled,
    cloudSyncConsent,
    voiceOnlineConsent,
    dashboardCardOrder,
    hiddenDashboardCards,
    favoriteToolIds,
  ];
}

class SemesterModel extends Equatable {
  const SemesterModel({
    required this.id,
    required this.name,
    required this.startDate,
    required this.endDate,
    this.isActive = true,
    this.isArchived = false,
    required this.updatedAt,
    this.version = 1,
  });

  final String id;
  final String name;
  final DateTime startDate;
  final DateTime endDate;
  final bool isActive;
  final bool isArchived;
  final DateTime updatedAt;
  final int version;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'startDate': startDate.toIso8601String(),
    'endDate': endDate.toIso8601String(),
    'isActive': isActive ? 1 : 0,
    'isArchived': isArchived ? 1 : 0,
    'updatedAt': updatedAt.toIso8601String(),
    'version': version,
  };

  factory SemesterModel.fromJson(Map<String, dynamic> json) => SemesterModel(
    id: json['id'] as String,
    name: json['name'] as String,
    startDate: DateTime.parse(json['startDate'] as String),
    endDate: DateTime.parse(json['endDate'] as String),
    isActive: (json['isActive'] == 1 || json['isActive'] == true),
    isArchived: (json['isArchived'] == 1 || json['isArchived'] == true),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
    version: (json['version'] as num?)?.toInt() ?? 1,
  );

  @override
  List<Object?> get props => [
    id,
    name,
    startDate,
    endDate,
    isActive,
    isArchived,
    updatedAt,
    version,
  ];
}

class SubjectModel extends Equatable {
  const SubjectModel({
    required this.id,
    required this.code,
    required this.title,
    required this.colorHex,
    this.semesterId,
    this.instructor,
    this.materials = const [],
    required this.updatedAt,
    this.version = 1,
  });

  final String id;
  final String code;
  final String title;
  final int colorHex;
  final String? semesterId;
  final String? instructor;
  final List<String> materials;
  final DateTime updatedAt;
  final int version;

  Map<String, dynamic> toJson() => {
    'id': id,
    'code': code,
    'title': title,
    'colorHex': colorHex,
    'semesterId': semesterId,
    'instructor': instructor,
    'materials': materials,
    'updatedAt': updatedAt.toIso8601String(),
    'version': version,
  };

  factory SubjectModel.fromJson(Map<String, dynamic> json) => SubjectModel(
    id: json['id'] as String,
    code: json['code'] as String,
    title: json['title'] as String,
    colorHex: (json['colorHex'] as num).toInt(),
    semesterId: json['semesterId'] as String?,
    instructor: json['instructor'] as String?,
    materials: (json['materials'] as List?)?.cast<String>() ?? const [],
    updatedAt: DateTime.parse(json['updatedAt'] as String),
    version: (json['version'] as num?)?.toInt() ?? 1,
  );

  @override
  List<Object?> get props => [
    id,
    code,
    title,
    colorHex,
    semesterId,
    instructor,
    materials,
    updatedAt,
    version,
  ];
}

class SubtaskItem extends Equatable {
  const SubtaskItem({required this.id, required this.title, this.done = false});

  final String id;
  final String title;
  final bool done;

  SubtaskItem copyWith({String? title, bool? done}) =>
      SubtaskItem(id: id, title: title ?? this.title, done: done ?? this.done);

  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'done': done};

  factory SubtaskItem.fromJson(Map<String, dynamic> json) => SubtaskItem(
    id: json['id'] as String,
    title: json['title'] as String,
    done: json['done'] as bool? ?? false,
  );

  @override
  List<Object?> get props => [id, title, done];
}

class TaskModel extends Equatable {
  const TaskModel({
    required this.id,
    required this.title,
    this.notes = '',
    this.subjectId,
    this.dueDate,
    this.status = TaskStatus.todo,
    this.priority = TaskPriority.medium,
    this.manualPriorityOverride,
    this.importanceWeight = 3,
    this.estimatedMinutes = 60,
    this.subtasks = const [],
    this.attachmentIds = const [],
    this.recurrenceRule,
    this.sourceAnnouncementId,
    required this.createdAt,
    required this.updatedAt,
    this.version = 1,
  });

  final String id;
  final String title;
  final String notes;
  final String? subjectId;
  final DateTime? dueDate;
  final TaskStatus status;
  final TaskPriority priority;
  final TaskPriority? manualPriorityOverride;
  final int importanceWeight; // 1-5
  final int estimatedMinutes;
  final List<SubtaskItem> subtasks;
  final List<String> attachmentIds;
  final String? recurrenceRule; // none, daily, weekly, monthly
  final String? sourceAnnouncementId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int version;

  TaskModel copyWith({
    String? title,
    String? notes,
    String? subjectId,
    bool clearSubjectId = false,
    DateTime? dueDate,
    bool clearDueDate = false,
    TaskStatus? status,
    TaskPriority? priority,
    TaskPriority? manualPriorityOverride,
    bool clearOverride = false,
    int? importanceWeight,
    int? estimatedMinutes,
    List<SubtaskItem>? subtasks,
    List<String>? attachmentIds,
    String? recurrenceRule,
    bool clearRecurrence = false,
    String? sourceAnnouncementId,
    DateTime? updatedAt,
    int? version,
  }) {
    return TaskModel(
      id: id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      subjectId: clearSubjectId ? null : (subjectId ?? this.subjectId),
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      status: status ?? this.status,
      priority: priority ?? this.priority,
      manualPriorityOverride: clearOverride
          ? null
          : (manualPriorityOverride ?? this.manualPriorityOverride),
      importanceWeight: importanceWeight ?? this.importanceWeight,
      estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
      subtasks: subtasks ?? this.subtasks,
      attachmentIds: attachmentIds ?? this.attachmentIds,
      recurrenceRule:
          clearRecurrence ? null : (recurrenceRule ?? this.recurrenceRule),
      sourceAnnouncementId: sourceAnnouncementId ?? this.sourceAnnouncementId,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      version: version ?? this.version,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'notes': notes,
    'subjectId': subjectId,
    'dueDate': dueDate?.toIso8601String(),
    'status': status.name,
    'priority': priority.name,
    'manualPriorityOverride': manualPriorityOverride?.name,
    'importanceWeight': importanceWeight,
    'estimatedMinutes': estimatedMinutes,
    'subtasks': subtasks.map((e) => e.toJson()).toList(),
    'attachmentIds': attachmentIds,
    'recurrenceRule': recurrenceRule,
    'sourceAnnouncementId': sourceAnnouncementId,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'version': version,
  };

  factory TaskModel.fromJson(Map<String, dynamic> json) => TaskModel(
    id: json['id'] as String,
    title: json['title'] as String,
    notes: json['notes'] as String? ?? '',
    subjectId: json['subjectId'] as String?,
    dueDate: json['dueDate'] != null
        ? DateTime.parse(json['dueDate'] as String)
        : null,
    status: TaskStatus.values.firstWhere(
      (e) => e.name == json['status'],
      orElse: () => TaskStatus.todo,
    ),
    priority: TaskPriority.values.firstWhere(
      (e) => e.name == json['priority'],
      orElse: () => TaskPriority.medium,
    ),
    manualPriorityOverride: json['manualPriorityOverride'] != null
        ? TaskPriority.values.firstWhere(
            (e) => e.name == json['manualPriorityOverride'],
            orElse: () => TaskPriority.medium,
          )
        : null,
    importanceWeight: (json['importanceWeight'] as num?)?.toInt() ?? 3,
    estimatedMinutes: (json['estimatedMinutes'] as num?)?.toInt() ?? 60,
    subtasks: (json['subtasks'] as List? ?? const [])
        .map((e) => SubtaskItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList(),
    attachmentIds: (json['attachmentIds'] as List?)?.cast<String>() ?? const [],
    recurrenceRule: json['recurrenceRule'] as String?,
    sourceAnnouncementId: json['sourceAnnouncementId'] as String?,
    createdAt: DateTime.parse(json['createdAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
    version: (json['version'] as num?)?.toInt() ?? 1,
  );

  @override
  List<Object?> get props => [
    id,
    title,
    notes,
    subjectId,
    dueDate,
    status,
    priority,
    manualPriorityOverride,
    importanceWeight,
    estimatedMinutes,
    subtasks,
    attachmentIds,
    recurrenceRule,
    sourceAnnouncementId,
    createdAt,
    updatedAt,
    version,
  ];
}

class TaskHistoryEntry extends Equatable {
  const TaskHistoryEntry({
    required this.id,
    required this.taskId,
    required this.action,
    required this.snapshotJson,
    required this.recordedAt,
  });

  final String id;
  final String taskId;
  final String action;
  final Map<String, dynamic> snapshotJson;
  final DateTime recordedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'taskId': taskId,
    'action': action,
    'snapshotJson': snapshotJson,
    'recordedAt': recordedAt.toIso8601String(),
  };

  factory TaskHistoryEntry.fromJson(Map<String, dynamic> json) =>
      TaskHistoryEntry(
        id: json['id'] as String,
        taskId: json['taskId'] as String,
        action: json['action'] as String,
        snapshotJson: Map<String, dynamic>.from(
          json['snapshotJson'] as Map? ?? const {},
        ),
        recordedAt: DateTime.parse(json['recordedAt'] as String),
      );

  @override
  List<Object?> get props => [id, taskId, action, snapshotJson, recordedAt];
}

class ScheduleEntryModel extends Equatable {
  const ScheduleEntryModel({
    required this.id,
    required this.title,
    this.subjectId,
    required this.dayOfWeek, // 1=Mon .. 7=Sun
    required this.startMinutes, // minutes from midnight 0..1439
    required this.endMinutes,
    this.room = '',
    this.kind = 'class', // class, exam, quiz, event, study, group_meeting
    this.specificDate, // non-null => one-time dated exam/quiz/event
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String? subjectId;
  final int dayOfWeek;
  final int startMinutes;
  final int endMinutes;
  final String room;
  final String kind;
  final DateTime? specificDate;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subjectId': subjectId,
    'dayOfWeek': dayOfWeek,
    'startMinutes': startMinutes,
    'endMinutes': endMinutes,
    'room': room,
    'kind': kind,
    'specificDate': specificDate?.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory ScheduleEntryModel.fromJson(Map<String, dynamic> json) =>
      ScheduleEntryModel(
        id: json['id'] as String,
        title: json['title'] as String,
        subjectId: json['subjectId'] as String?,
        dayOfWeek: (json['dayOfWeek'] as num).toInt(),
        startMinutes: (json['startMinutes'] as num).toInt(),
        endMinutes: (json['endMinutes'] as num).toInt(),
        room: json['room'] as String? ?? '',
        kind: json['kind'] as String? ?? 'class',
        specificDate: json['specificDate'] != null
            ? DateTime.tryParse(json['specificDate'] as String)
            : null,
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );

  @override
  List<Object?> get props => [
    id,
    title,
    subjectId,
    dayOfWeek,
    startMinutes,
    endMinutes,
    room,
    kind,
    specificDate,
    updatedAt,
  ];
}

class AnnouncementModel extends Equatable {
  const AnnouncementModel({
    required this.id,
    required this.title,
    required this.rawText,
    this.sourceLabel = 'Manual',
    this.imagePath,
    this.detectedDates = const [],
    this.detectedAmountsCentavos = const [],
    this.detectedRequirements = const [],
    required this.createdAt,
  });

  final String id;
  final String title;
  final String rawText;
  final String sourceLabel;
  final String? imagePath;
  final List<String> detectedDates;
  final List<int> detectedAmountsCentavos;
  final List<String> detectedRequirements;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'rawText': rawText,
    'sourceLabel': sourceLabel,
    'imagePath': imagePath,
    'detectedDates': detectedDates,
    'detectedAmountsCentavos': detectedAmountsCentavos,
    'detectedRequirements': detectedRequirements,
    'createdAt': createdAt.toIso8601String(),
  };

  factory AnnouncementModel.fromJson(Map<String, dynamic> json) =>
      AnnouncementModel(
        id: json['id'] as String,
        title: json['title'] as String,
        rawText: json['rawText'] as String,
        sourceLabel: json['sourceLabel'] as String? ?? 'Manual',
        imagePath: json['imagePath'] as String?,
        detectedDates:
            (json['detectedDates'] as List?)?.cast<String>() ?? const [],
        detectedAmountsCentavos:
            (json['detectedAmountsCentavos'] as List?)
                ?.map((e) => (e as num).toInt())
                .toList() ??
            const [],
        detectedRequirements:
            (json['detectedRequirements'] as List?)?.cast<String>() ?? const [],
        createdAt: DateTime.parse(json['createdAt'] as String),
      );

  @override
  List<Object?> get props => [
    id,
    title,
    rawText,
    sourceLabel,
    imagePath,
    detectedDates,
    detectedAmountsCentavos,
    detectedRequirements,
    createdAt,
  ];
}

class LedgerTransactionModel extends Equatable {
  const LedgerTransactionModel({
    required this.id,
    required this.title,
    required this.type,
    required this.amountCentavos,
    required this.category,
    required this.paymentMethod,
    required this.occurredAt,
    this.notes = '',
    this.receiptPath,
    this.savingsGoalId,
    this.isEssential = false,
    this.idempotencyKey,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String title;
  final TransactionType type;
  final int amountCentavos;
  final String category;
  final String paymentMethod;
  final DateTime occurredAt;
  final String notes;
  final String? receiptPath;
  final String? savingsGoalId;
  final bool isEssential;
  final String? idempotencyKey;
  final DateTime createdAt;
  final DateTime updatedAt;

  Money get money => Money(amountCentavos);

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'type': type.name,
    'amountCentavos': amountCentavos,
    'category': category,
    'paymentMethod': paymentMethod,
    'occurredAt': occurredAt.toIso8601String(),
    'notes': notes,
    'receiptPath': receiptPath,
    'savingsGoalId': savingsGoalId,
    'isEssential': isEssential,
    'idempotencyKey': idempotencyKey,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory LedgerTransactionModel.fromJson(Map<String, dynamic> json) =>
      LedgerTransactionModel(
        id: json['id'] as String,
        title: json['title'] as String,
        type: TransactionType.values.firstWhere(
          (e) => e.name == json['type'],
          orElse: () => TransactionType.expense,
        ),
        amountCentavos: (json['amountCentavos'] as num).toInt(),
        category: json['category'] as String? ?? 'Other',
        paymentMethod: json['paymentMethod'] as String? ?? 'Cash',
        occurredAt: DateTime.parse(json['occurredAt'] as String),
        notes: json['notes'] as String? ?? '',
        receiptPath: json['receiptPath'] as String?,
        savingsGoalId: json['savingsGoalId'] as String?,
        isEssential: json['isEssential'] as bool? ?? false,
        idempotencyKey: json['idempotencyKey'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );

  @override
  List<Object?> get props => [
    id,
    title,
    type,
    amountCentavos,
    category,
    paymentMethod,
    occurredAt,
    notes,
    receiptPath,
    savingsGoalId,
    isEssential,
    idempotencyKey,
    createdAt,
    updatedAt,
  ];
}

class SavingsGoalModel extends Equatable {
  const SavingsGoalModel({
    required this.id,
    required this.name,
    required this.targetCentavos,
    required this.savedCentavos,
    this.isEmergencyFund = false,
    this.isEnvelope = false,
    this.targetDate,
    this.weeklyContributionCentavos = 0,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final int targetCentavos;
  final int savedCentavos;
  final bool isEmergencyFund;
  final bool isEnvelope;
  final DateTime? targetDate;
  final int weeklyContributionCentavos;
  final DateTime updatedAt;

  double get progressRatio => targetCentavos <= 0
      ? 0
      : (savedCentavos / targetCentavos).clamp(0.0, 1.0);

  SavingsGoalModel copyWith({
    String? name,
    int? targetCentavos,
    int? savedCentavos,
    bool? isEmergencyFund,
    bool? isEnvelope,
    DateTime? targetDate,
    int? weeklyContributionCentavos,
    DateTime? updatedAt,
  }) => SavingsGoalModel(
    id: id,
    name: name ?? this.name,
    targetCentavos: targetCentavos ?? this.targetCentavos,
    savedCentavos: savedCentavos ?? this.savedCentavos,
    isEmergencyFund: isEmergencyFund ?? this.isEmergencyFund,
    isEnvelope: isEnvelope ?? this.isEnvelope,
    targetDate: targetDate ?? this.targetDate,
    weeklyContributionCentavos:
        weeklyContributionCentavos ?? this.weeklyContributionCentavos,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'targetCentavos': targetCentavos,
    'savedCentavos': savedCentavos,
    'isEmergencyFund': isEmergencyFund,
    'isEnvelope': isEnvelope,
    'targetDate': targetDate?.toIso8601String(),
    'weeklyContributionCentavos': weeklyContributionCentavos,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory SavingsGoalModel.fromJson(Map<String, dynamic> json) =>
      SavingsGoalModel(
        id: json['id'] as String,
        name: json['name'] as String,
        targetCentavos: (json['targetCentavos'] as num).toInt(),
        savedCentavos: (json['savedCentavos'] as num).toInt(),
        isEmergencyFund: json['isEmergencyFund'] as bool? ?? false,
        isEnvelope: json['isEnvelope'] as bool? ?? false,
        targetDate: json['targetDate'] != null
            ? DateTime.parse(json['targetDate'] as String)
            : null,
        weeklyContributionCentavos:
            (json['weeklyContributionCentavos'] as num?)?.toInt() ?? 0,
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );

  @override
  List<Object?> get props => [
    id,
    name,
    targetCentavos,
    savedCentavos,
    isEmergencyFund,
    isEnvelope,
    targetDate,
    weeklyContributionCentavos,
    updatedAt,
  ];
}

class QuickNoteModel extends Equatable {
  const QuickNoteModel({
    required this.id,
    required this.title,
    required this.content,
    this.subjectId,
    this.tags = const [],
    required this.updatedAt,
  });

  final String id;
  final String title;
  final String content;
  final String? subjectId;
  final List<String> tags;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'content': content,
    'subjectId': subjectId,
    'tags': tags,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory QuickNoteModel.fromJson(Map<String, dynamic> json) => QuickNoteModel(
    id: json['id'] as String,
    title: json['title'] as String,
    content: json['content'] as String? ?? '',
    subjectId: json['subjectId'] as String?,
    tags: (json['tags'] as List?)?.cast<String>() ?? const [],
    updatedAt: DateTime.parse(json['updatedAt'] as String),
  );

  @override
  List<Object?> get props => [id, title, content, subjectId, tags, updatedAt];
}

class FlashcardModel extends Equatable {
  const FlashcardModel({
    required this.id,
    required this.deckTitle,
    required this.front,
    required this.back,
    this.intervalDays = 1,
    this.easeFactor = 2.5,
    this.repetitions = 0,
    required this.nextReviewAt,
  });

  final String id;
  final String deckTitle;
  final String front;
  final String back;
  final int intervalDays;
  final double easeFactor;
  final int repetitions;
  final DateTime nextReviewAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'deckTitle': deckTitle,
    'front': front,
    'back': back,
    'intervalDays': intervalDays,
    'easeFactor': easeFactor,
    'repetitions': repetitions,
    'nextReviewAt': nextReviewAt.toIso8601String(),
  };

  factory FlashcardModel.fromJson(Map<String, dynamic> json) => FlashcardModel(
    id: json['id'] as String,
    deckTitle: json['deckTitle'] as String,
    front: json['front'] as String,
    back: json['back'] as String,
    intervalDays: (json['intervalDays'] as num?)?.toInt() ?? 1,
    easeFactor: (json['easeFactor'] as num?)?.toDouble() ?? 2.5,
    repetitions: (json['repetitions'] as num?)?.toInt() ?? 0,
    nextReviewAt: DateTime.parse(json['nextReviewAt'] as String),
  );

  @override
  List<Object?> get props => [
    id,
    deckTitle,
    front,
    back,
    intervalDays,
    easeFactor,
    repetitions,
    nextReviewAt,
  ];
}

class GradeComponentModel extends Equatable {
  const GradeComponentModel({
    required this.id,
    required this.subjectId,
    required this.name,
    required this.weightPercent,
    this.scorePercent,
  });

  final String id;
  final String subjectId;
  final String name;
  final double weightPercent;
  final double? scorePercent;

  Map<String, dynamic> toJson() => {
    'id': id,
    'subjectId': subjectId,
    'name': name,
    'weightPercent': weightPercent,
    'scorePercent': scorePercent,
  };

  factory GradeComponentModel.fromJson(Map<String, dynamic> json) =>
      GradeComponentModel(
        id: json['id'] as String,
        subjectId: json['subjectId'] as String,
        name: json['name'] as String,
        weightPercent: (json['weightPercent'] as num).toDouble(),
        scorePercent: (json['scorePercent'] as num?)?.toDouble(),
      );

  @override
  List<Object?> get props => [id, subjectId, name, weightPercent, scorePercent];
}

class SyncOutboxItem extends Equatable {
  const SyncOutboxItem({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.operation, // upsert, delete
    required this.payload,
    required this.idempotencyKey,
    this.retryCount = 0,
    this.nextRetryAt,
    required this.createdAt,
  });

  final String id;
  final String entityType;
  final String entityId;
  final String operation;
  final Map<String, dynamic> payload;
  final String idempotencyKey;
  final int retryCount;
  final DateTime? nextRetryAt;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'entityType': entityType,
    'entityId': entityId,
    'operation': operation,
    'payload': payload,
    'idempotencyKey': idempotencyKey,
    'retryCount': retryCount,
    'nextRetryAt': nextRetryAt?.toIso8601String(),
    'createdAt': createdAt.toIso8601String(),
  };

  factory SyncOutboxItem.fromJson(Map<String, dynamic> json) => SyncOutboxItem(
    id: json['id'] as String,
    entityType: json['entityType'] as String,
    entityId: json['entityId'] as String,
    operation: json['operation'] as String,
    payload: Map<String, dynamic>.from(json['payload'] as Map? ?? const {}),
    idempotencyKey: json['idempotencyKey'] as String,
    retryCount: (json['retryCount'] as num?)?.toInt() ?? 0,
    nextRetryAt: json['nextRetryAt'] != null
        ? DateTime.parse(json['nextRetryAt'] as String)
        : null,
    createdAt: DateTime.parse(json['createdAt'] as String),
  );

  @override
  List<Object?> get props => [
    id,
    entityType,
    entityId,
    operation,
    payload,
    idempotencyKey,
    retryCount,
    nextRetryAt,
    createdAt,
  ];
}
