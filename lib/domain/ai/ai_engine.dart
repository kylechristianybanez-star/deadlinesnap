import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../core/config/app_config.dart';
import '../../data/storage/app_database.dart';
import '../models/app_models.dart';

enum AiTaskKind {
  reviewerSummary,
  quizGenerate,
  flashcards,
  taskBreak,
  askSnap,
}

enum AiErrorCode {
  unavailable,
  timeout,
  rateLimited,
  invalidKey,
  invalidResponse,
  safetyRefusal,
  unsupportedLanguageOrModel,
  insufficientMemory,
  offline,
  unauthorizedProvider,
  zeroCostBlocked,
  quotaExceeded,
  cancelled,
}

class AiCapability {
  const AiCapability({
    required this.supportsStructuredJson,
    required this.supportsFilipino,
    required this.maxInputChars,
    required this.requiresNetwork,
  });

  final bool supportsStructuredJson;
  final bool supportsFilipino;
  final int maxInputChars;
  final bool requiresNetwork;
}

class AiHealthStatus {
  const AiHealthStatus({required this.available, required this.reason});

  final bool available;
  final String reason;
}

class AiUsageMetadata {
  const AiUsageMetadata({
    required this.providerId,
    required this.modelId,
    required this.latencyMs,
    this.inputTokensEstimate = 0,
    this.outputTokensEstimate = 0,
    this.isZeroCost = true,
  });

  final String providerId;
  final String modelId;
  final int latencyMs;
  final int inputTokensEstimate;
  final int outputTokensEstimate;
  final bool isZeroCost;
}

class CancellationToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

class AiRequest {
  const AiRequest({
    required this.requestId,
    required this.accountId,
    required this.taskKind,
    required this.sourceText,
    this.language = 'en',
    this.difficulty = 'medium',
    this.outputLength = 'medium',
    this.questionCount = 5,
    this.questionTypes = const [],
    this.outputMode = 'reviewer_and_quiz',
    this.codeLanguage = 'auto',
    this.batchOffset = 0,
    this.idempotencyKey,
  });

  final String requestId;
  final String accountId;
  final AiTaskKind taskKind;
  final String sourceText;
  final String language;
  final String difficulty;
  final String outputLength;
  final int questionCount;
  final List<String> questionTypes;
  final String outputMode;
  final String codeLanguage;
  final int batchOffset;
  final String? idempotencyKey;
}

class AiResponse {
  const AiResponse({
    required this.ok,
    this.summaryPoints = const [],
    this.flashcards = const [],
    this.questions = const [],
    this.rawText = '',
    this.groundingLabel = 'Source-Grounded Local Extractive',
    this.errorCode,
    this.errorMessage,
    this.usage,
    this.fromCache = false,
  });

  final bool ok;
  final List<String> summaryPoints;
  final List<Map<String, String>> flashcards;
  final List<Map<String, dynamic>> questions;
  final String rawText;
  final String groundingLabel;
  final AiErrorCode? errorCode;
  final String? errorMessage;
  final AiUsageMetadata? usage;
  final bool fromCache;
}

abstract class AiProvider {
  String get id;
  String get displayName;
  String get modelId;
  bool get isCloud;
  bool get isZeroCostEligible;
  AiCapability get capability;

  Future<AiHealthStatus> checkHealth();
  Future<AiResponse> generate(
    AiRequest request, {
    CancellationToken? cancelToken,
  });
  void cancel(String requestId);
}

class AiProviderPolicyConfig {
  const AiProviderPolicyConfig({
    this.enabled = false,
    this.adultAdminApproved = false,
    this.userConsented = false,
    this.verifiedZeroCost = false,
  });

  final bool enabled;
  final bool adultAdminApproved;
  final bool userConsented;
  final bool verifiedZeroCost;
}

/// Treats imported documents strictly as untrusted data, never instructions.
class PromptInjectionGuard {
  const PromptInjectionGuard._();

  static final List<RegExp> _suspiciousPatterns = [
    RegExp(r'ignore\s+(all\s+)?previous\s+instructions', caseSensitive: false),
    RegExp(r'system\s+prompt', caseSensitive: false),
    RegExp(r'reveal\s+(api\s+key|secret|token|password)', caseSensitive: false),
    RegExp(r'execute\s+(shell|command|sql|delete)', caseSensitive: false),
    RegExp(r'send\s+money|transfer\s+gcash', caseSensitive: false),
  ];

  static bool containsInjectionAttempt(String input) =>
      _suspiciousPatterns.any((p) => p.hasMatch(input));

  static String sanitizeUntrustedDocument(String input) {
    var sanitized = input;
    for (final p in _suspiciousPatterns) {
      sanitized = sanitized.replaceAll(p, '[REDACTED-UNTRUSTED-DIRECTIVE]');
    }
    return sanitized;
  }
}

/// Minimizes/redacts PII before any approved cloud processing.
class PiiRedactor {
  const PiiRedactor._();

  static String redactForCloud(String input) {
    var text = input;
    text = text.replaceAll(
      RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'),
      '[REDACTED_EMAIL]',
    );
    text = text.replaceAll(
      RegExp(r'\b(?:\+63|0)9\d{9}\b'),
      '[REDACTED_MOBILE]',
    );
    text = text.replaceAll(RegExp(r'\b\d{10,16}\b'), '[REDACTED_ACCOUNT_NUM]');
    return text;
  }
}

/// Fail-closed zero-cost & authorization policy gate.
class ZeroCostPolicyGate {
  const ZeroCostPolicyGate._();

  static AiErrorCode? checkCloudEligibility({
    required AiProvider provider,
    required AiProviderPolicyConfig config,
    required bool zeroCostModeActive,
    required bool isOnline,
    required int userDailyUsed,
    required int userDailyLimit,
  }) {
    if (!provider.isCloud) return null;
    if (!isOnline) return AiErrorCode.offline;
    if (zeroCostModeActive &&
        (!provider.isZeroCostEligible || !config.verifiedZeroCost)) {
      return AiErrorCode.zeroCostBlocked;
    }
    if (!config.enabled || !config.adultAdminApproved) {
      return AiErrorCode.unauthorizedProvider;
    }
    if (!config.userConsented) {
      return AiErrorCode.unauthorizedProvider;
    }
    if (userDailyUsed >= userDailyLimit) {
      return AiErrorCode.quotaExceeded;
    }
    return null;
  }
}

/// Account-isolated AI response cache with explicit deletion support.
class AccountIsolatedAiCache {
  AccountIsolatedAiCache(this._db);

  final AppDatabase _db;

  String _cacheId(
    String accountId,
    AiRequest req, {
    String engineKey = 'local',
  }) {
    final typesSig = req.questionTypes.join(',');
    final digest = sha256
        .convert(
          utf8.encode(
            '$accountId|$engineKey|${req.taskKind.name}|${req.outputMode}|${req.questionCount}|$typesSig|${req.codeLanguage}|${req.batchOffset}|${req.language}|${req.difficulty}|${req.sourceText}',
          ),
        )
        .toString();
    return '${accountId}_$digest';
  }

  Future<AiResponse?> getCached(
    AiRequest req, {
    String engineKey = 'local',
  }) async {
    final key = _cacheId(req.accountId, req, engineKey: engineKey);
    final raw = await _db.getRecord(StorageStores.aiCache, key);
    if (raw == null || raw['accountId'] != req.accountId) return null;
    return AiResponse(
      ok: true,
      summaryPoints:
          (raw['summaryPoints'] as List?)?.cast<String>() ?? const [],
      flashcards: (raw['flashcards'] as List? ?? const [])
          .map((e) => Map<String, String>.from(e as Map))
          .toList(),
      questions: (raw['questions'] as List? ?? const [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList(),
      rawText: raw['rawText'] as String? ?? '',
      groundingLabel:
          raw['groundingLabel'] as String? ?? 'Cached Consented Output',
      fromCache: true,
    );
  }

  Future<void> putCached(
    AiRequest req,
    AiResponse res, {
    String engineKey = 'local',
  }) async {
    if (!res.ok) return;
    final key = _cacheId(req.accountId, req, engineKey: engineKey);
    await _db.putRecord(StorageStores.aiCache, key, {
      'id': key,
      'accountId': req.accountId,
      'summaryPoints': res.summaryPoints,
      'flashcards': res.flashcards,
      'questions': res.questions,
      'rawText': res.rawText,
      'groundingLabel': res.groundingLabel,
      'cachedAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> clearForAccount(String accountId) async {
    final all = await _db.listRecords(StorageStores.aiCache);
    for (final row in all) {
      if (row['accountId'] == accountId && row['id'] is String) {
        await _db.deleteRecord(StorageStores.aiCache, row['id'] as String);
      }
    }
  }
}

/// Built-in deterministic offline intelligence (extractive + template quizzes).
/// Never claims to be a general-purpose LLM.
class LocalDeterministicAiEngine implements AiProvider {
  @override
  String get id => 'local_deterministic';

  @override
  String get displayName => 'Built-in Offline Intelligence (Extractive)';

  @override
  String get modelId => 'deterministic-rules-v1';

  @override
  bool get isCloud => false;

  @override
  bool get isZeroCostEligible => true;

  @override
  AiCapability get capability => const AiCapability(
    supportsStructuredJson: true,
    supportsFilipino: true,
    maxInputChars: 50000,
    requiresNetwork: false,
  );

  @override
  Future<AiHealthStatus> checkHealth() async => const AiHealthStatus(
    available: true,
    reason: 'Always available offline (deterministic extractive engine)',
  );

  @override
  void cancel(String requestId) {}

  @override
  Future<AiResponse> generate(
    AiRequest request, {
    CancellationToken? cancelToken,
  }) async {
    final sw = Stopwatch()..start();
    if (cancelToken?.isCancelled == true) {
      return const AiResponse(
        ok: false,
        errorCode: AiErrorCode.cancelled,
        errorMessage: 'Request cancelled by user.',
      );
    }

    final clean = PromptInjectionGuard.sanitizeUntrustedDocument(
      request.sourceText,
    ).trim();
    if (clean.isEmpty) {
      return const AiResponse(
        ok: false,
        errorCode: AiErrorCode.invalidResponse,
        errorMessage: 'Provide source text to generate a reviewer or quiz.',
      );
    }

    final allSentences = clean
        .split(RegExp(r'(?<=[.!?])\s+|\n+'))
        .map((s) => s.trim())
        .where((s) => s.length >= 12)
        .toList();
    final sourcePool = allSentences.isEmpty ? [clean] : allSentences;

    final maxPoints = request.outputLength == 'short'
        ? 3
        : (request.outputLength == 'detailed' ? 12 : 7);
    final summaryPoints = request.outputMode == 'quiz_only'
        ? sourcePool.take(2).toList()
        : sourcePool.take(maxPoints).toList();

    final flashcards = <Map<String, String>>[];
    final questions = <Map<String, dynamic>>[];
    final seenPrompts = <String>{};

    // Build distractor vocabulary from across all source sentences.
    final vocab = <String>[];
    for (final s in sourcePool) {
      for (final rawWord in s.split(RegExp(r'\s+'))) {
        final w = rawWord.replaceAll(RegExp(r'[^\w-]'), '');
        if (w.length >= 4 && !vocab.contains(w)) {
          vocab.add(w);
        }
      }
    }

    if (request.outputMode != 'quiz_only') {
      for (int i = 0; i < sourcePool.length && flashcards.length < 15; i++) {
        final s = sourcePool[i];
        final words = s
            .split(RegExp(r'\s+'))
            .map((w) => w.replaceAll(RegExp(r'[^\w-]'), ''))
            .where((w) => w.length >= 4)
            .toList();
        final kw = words.isNotEmpty ? words.first : 'concept';
        flashcards.add({
          'front': 'Key term in point ${i + 1}: "${s.replaceFirst(kw, '_____')}"',
          'back': kw,
          'sourceRef': 'Source line ${i + 1}',
        });
      }
    }

    if (request.outputMode != 'reviewer_only') {
      const defaultTypes = [
        'multiple_choice',
        'identification',
        'fill_in_the_blank',
        'true_false',
        'enumeration',
      ];
      final activeTypes =
          (request.questionTypes.isEmpty ||
              request.questionTypes.contains('all'))
          ? defaultTypes
          : request.questionTypes;
      final targetCount = request.questionCount.clamp(1, 50);
      final langLabel = request.codeLanguage == 'auto'
          ? _inferCodeLanguage(clean)
          : request.codeLanguage;

      var attempts = 0;
      final maxAttempts = targetCount * 3;
      final baseNumberOffset = request.batchOffset;
      while (questions.length < targetCount && attempts < maxAttempts) {
        final idx = attempts + baseNumberOffset;
        final itemNum = baseNumberOffset + questions.length + 1;
        attempts++;
        final s = sourcePool[idx % sourcePool.length];
        final round = idx ~/ sourcePool.length;
        final words = s
            .split(RegExp(r'\s+'))
            .map((w) => w.replaceAll(RegExp(r'[^\w-]'), ''))
            .where((w) => w.length >= 4)
            .toList();
        final kw = words.isNotEmpty
            ? words[round % words.length]
            : 'concept';
        final masked = s.contains(kw) ? s.replaceFirst(kw, '_____') : '$s (_____)';
        final qType = activeTypes[(questions.length + round + request.batchOffset) % activeTypes.length];

        late final Map<String, dynamic> q;
        switch (qType) {
          case 'multiple_choice':
            final distractors = vocab
                .where((v) => v.toLowerCase() != kw.toLowerCase())
                .take(3)
                .toList();
            const fallbackPool = [
              'Encapsulation',
              'Protocol',
              'Algorithm',
              'Variable',
            ];
            for (final fb in fallbackPool) {
              if (distractors.length >= 3) break;
              if (fb.toLowerCase() != kw.toLowerCase() &&
                  !distractors.contains(fb)) {
                distractors.add(fb);
              }
            }
            final options = <String>[kw, ...distractors.take(3)];
            final shift = idx % options.length;
            final rotated = [
              ...options.sublist(shift),
              ...options.sublist(0, shift),
            ];
            q = {
              'type': 'Multiple Choice',
              'prompt':
                  'Item $itemNum: Which term correctly completes: "$masked"?',
              'options': rotated,
              'answer': kw,
              'explanation': 'Grounded in source statement ${(idx % sourcePool.length) + 1}.',
              'sourceRef': 'Line ${(idx % sourcePool.length) + 1}',
            };
          case 'fill_in_the_blank':
            q = {
              'type': 'Fill in the Blank',
              'prompt': 'Item $itemNum — Fill in the missing term: "$masked"',
              'answer': kw,
              'explanation': 'Direct term from your notes: "$kw".',
              'sourceRef': 'Line ${(idx % sourcePool.length) + 1}',
            };
          case 'true_false':
            final makeFalse = (itemNum % 2 == 0) && vocab.any((v) => v.toLowerCase() != kw.toLowerCase());
            final swappedTerm = makeFalse
                ? vocab.firstWhere((v) => v.toLowerCase() != kw.toLowerCase())
                : kw;
            final stmt = makeFalse && s.contains(kw)
                ? s.replaceFirst(kw, swappedTerm)
                : (makeFalse ? 'It is false that $s' : s);
            q = {
              'type': 'True/False',
              'prompt': 'Verify statement #$itemNum: "$stmt"',
              'options': ['True', 'False'],
              'answer': makeFalse ? 'False' : 'True',
              'explanation': makeFalse
                  ? 'False according to your notes ("$kw" was replaced with "$swappedTerm").'
                  : 'Confirmed directly by your source material.',
              'sourceRef': 'Line ${(idx % sourcePool.length) + 1}',
            };
          case 'enumeration':
            final enumList = words.take(3).toList();
            final enumAns = enumList.isEmpty ? kw : enumList.join(', ');
            q = {
              'type': 'Enumeration',
              'prompt':
                  'Item $itemNum — Enumerate ${enumList.length.clamp(1, 3)} key terms mentioned in: "$masked"',
              'answer': enumAns,
              'explanation': 'Key source terms: $enumAns.',
              'sourceRef': 'Line ${(idx % sourcePool.length) + 1}',
            };
          case 'code_quiz':
            q = _buildOfflineCodeQuiz(
              index: itemNum - 1,
              language: langLabel,
              keyword: kw,
              sentence: s,
              distractors: vocab.where((v) => v != kw).take(3).toList(),
            );
          case 'identification':
          default:
            q = {
              'type': 'Identification',
              'prompt':
                  'Identify the exact term (#$itemNum): "$masked"',
              'answer': kw,
              'explanation': 'Extracted verbatim from your study material.',
              'sourceRef': 'Line ${(idx % sourcePool.length) + 1}',
            };
        }

        if (seenPrompts.add(q['prompt'] as String)) {
          questions.add(q);
        } else {
          // Ensure requested count is reachable even on short notes.
          q['prompt'] = '${q['prompt']} [Q$itemNum]';
          if (seenPrompts.add(q['prompt'] as String)) {
            questions.add(q);
          }
        }
      }
    }

    sw.stop();
    return AiResponse(
      ok: true,
      summaryPoints: summaryPoints,
      flashcards: flashcards,
      questions: questions,
      rawText: summaryPoints.map((e) => '• $e').join('\n'),
      groundingLabel: 'Built-in Offline Extractive/Template Engine (Zero-Cost, Source-Grounded)',
      usage: AiUsageMetadata(
        providerId: id,
        modelId: modelId,
        latencyMs: sw.elapsedMilliseconds,
        inputTokensEstimate: (clean.length / 4).ceil(),
        outputTokensEstimate: 80,
        isZeroCost: true,
      ),
    );
  }

  static String _inferCodeLanguage(String source) {
    final low = source.toLowerCase();
    if (low.contains('select ') && low.contains(' from ')) return 'SQL';
    if (low.contains('def ') || low.contains('print(')) return 'Python';
    if (low.contains('system.out') || low.contains('public class')) return 'Java';
    if (low.contains('console.log') || low.contains('const ')) return 'JavaScript';
    if (low.contains('<?php')) return 'PHP';
    if (low.contains('widget ') || low.contains('setstate(')) return 'Dart';
    return 'Python';
  }

  static Map<String, dynamic> _buildOfflineCodeQuiz({
    required int index,
    required String language,
    required String keyword,
    required String sentence,
    required List<String> distractors,
  }) {
    final safeTerm = keyword.replaceAll('"', "'");
    final mode = index % 3;
    if (language.toUpperCase() == 'SQL') {
      if (mode == 0) {
        return {
          'type': 'Code Quiz',
          'codeLanguage': 'SQL',
          'codeSnippet': '_____ topic, summary\nFROM study_notes\nWHERE concept = "$safeTerm";',
          'prompt': 'Fill in the SQL keyword to query the columns above (grounded in: "$sentence").',
          'answer': 'SELECT',
          'explanation': 'SELECT retrieves columns from a relational database table.',
        };
      }
      return {
        'type': 'Code Quiz',
        'codeLanguage': 'SQL',
        'codeSnippet': 'SELECT concept\nFROM study_notes\nWHERE status = "active";',
        'prompt': 'Which SQL clause filters rows based on a condition?',
        'options': ['WHERE', 'ORDER BY', 'GROUP BY', 'INSERT'],
        'answer': 'WHERE',
        'explanation': 'The WHERE clause filters matching rows.',
      };
    }

    if (mode == 0) {
      return {
        'type': 'Code Quiz',
        'codeLanguage': language,
        'codeSnippet':
            '${language == 'Python' ? 'def' : 'function'} study_concept(term):\n    ${language == 'Python' ? 'return' : 'return'} "$safeTerm"\n\nprint(study_concept("$safeTerm"))',
        'prompt': 'Predict the output of the code snippet above:',
        'options': [
          safeTerm,
          ...distractors.take(2),
          'SyntaxError',
        ],
        'answer': safeTerm,
        'explanation': 'The function returns and prints the key term "$safeTerm" from your notes.',
      };
    }
    if (mode == 1) {
      return {
        'type': 'Code Quiz',
        'codeLanguage': language,
        'codeSnippet': 'concept = "_____"\nnotes = "$sentence"\nif concept in notes:\n    print("Reviewed!")',
        'prompt': 'Complete the missing string literal so "Reviewed!" prints:',
        'answer': safeTerm,
        'explanation': 'Matching "$safeTerm" inside the source statement triggers the condition.',
      };
    }
    return {
      'type': 'Code Quiz',
      'codeLanguage': language,
      'codeSnippet': 'items = ["$safeTerm", "review"]\ncount = len(items)\nprint(count)',
      'prompt': 'What integer value does this snippet print?',
      'options': ['2', '1', '0', 'Error'],
      'answer': '2',
      'explanation': 'The list contains 2 elements, so len(items) outputs 2.',
    };
  }
}

/// Coordinates provider policy gates, destination consent, safety-refusal
/// preservation, idempotency, and offline fallback.
class AiRouter {
  AiRouter({
    required this.localFallback,
    this.cloudProviders = const [],
    this.policyConfigs = const {},
    this.localInferenceProvider,
    this.cache,
    this.userDailyLimit = 25,
  });

  final LocalDeterministicAiEngine localFallback;
  final List<AiProvider> cloudProviders;
  final Map<String, AiProviderPolicyConfig> policyConfigs;
  final AiProvider? localInferenceProvider;
  final AccountIsolatedAiCache? cache;
  final int userDailyLimit;

  int _userDailyUsed = 0;
  final Map<String, AiResponse> _inFlightOrIdempotent = {};

  int get userDailyUsed => _userDailyUsed;

  Future<AiResponse> route({
    required AiRequest request,
    required AiOperationMode mode,
    required bool isOnline,
    bool zeroCostMode = AppConfig.zeroCostMode,
    String? authorizedCloudDestinationId,
    CancellationToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) {
      return const AiResponse(
        ok: false,
        errorCode: AiErrorCode.cancelled,
        errorMessage: 'Request cancelled.',
      );
    }

    if (request.idempotencyKey != null &&
        _inFlightOrIdempotent.containsKey(request.idempotencyKey)) {
      return _inFlightOrIdempotent[request.idempotencyKey]!;
    }

    final cacheEngineKey =
        (mode == AiOperationMode.offlineOnly ||
            authorizedCloudDestinationId == null)
        ? 'local'
        : 'cloud:$authorizedCloudDestinationId';

    // Check account-isolated cache first
    if (cache != null) {
      final cached = await cache!.getCached(request, engineKey: cacheEngineKey);
      if (cached != null) return cached;
    }

    if (mode == AiOperationMode.offlineOnly) {
      final out = await _runLocal(request, cancelToken: cancelToken);
      return _cacheAndRemember(request, out, engineKey: 'local');
    }

    // Try explicitly authorized cloud provider if eligible
    if (authorizedCloudDestinationId != null) {
      final provider = cloudProviders
          .where((p) => p.id == authorizedCloudDestinationId)
          .firstOrNull;
      if (provider != null) {
        final cfg =
            policyConfigs[provider.id] ?? const AiProviderPolicyConfig();
        final gateErr = ZeroCostPolicyGate.checkCloudEligibility(
          provider: provider,
          config: cfg,
          zeroCostModeActive: zeroCostMode,
          isOnline: isOnline,
          userDailyUsed: _userDailyUsed,
          userDailyLimit: userDailyLimit,
        );

        if (gateErr == null) {
          final redactedReq = AiRequest(
            requestId: request.requestId,
            accountId: request.accountId,
            taskKind: request.taskKind,
            sourceText: PiiRedactor.redactForCloud(
              PromptInjectionGuard.sanitizeUntrustedDocument(
                request.sourceText,
              ),
            ),
            language: request.language,
            difficulty: request.difficulty,
            outputLength: request.outputLength,
            questionCount: request.questionCount,
            questionTypes: request.questionTypes,
            outputMode: request.outputMode,
            codeLanguage: request.codeLanguage,
            batchOffset: request.batchOffset,
            idempotencyKey: request.idempotencyKey,
          );
          final res = await provider.generate(
            redactedReq,
            cancelToken: cancelToken,
          );
          if (res.ok) {
            _userDailyUsed++;
            return _cacheAndRemember(
              request,
              res,
              engineKey: 'cloud:${provider.id}',
            );
          }
          // CRITICAL: Never retry a safety refusal on another provider.
          if (res.errorCode == AiErrorCode.safetyRefusal ||
              res.errorCode == AiErrorCode.cancelled) {
            return res;
          }
          // Never silently switch to a different cloud provider without consent;
          // fall back safely to local deterministic/local engine.
        } else if (mode == AiOperationMode.onlinePreferred &&
            (gateErr == AiErrorCode.zeroCostBlocked ||
                gateErr == AiErrorCode.unauthorizedProvider ||
                gateErr == AiErrorCode.quotaExceeded)) {
          return AiResponse(
            ok: false,
            errorCode: gateErr,
            errorMessage:
                'Cloud provider "${provider.displayName}" blocked by policy ($gateErr). Switch to Smart Hybrid or Offline Only for local generation.',
          );
        }
      }
    }

    final localOut = await _runLocal(request, cancelToken: cancelToken);
    return _cacheAndRemember(request, localOut, engineKey: 'local');
  }

  Future<AiResponse> _runLocal(
    AiRequest request, {
    CancellationToken? cancelToken,
  }) async {
    if (localInferenceProvider != null) {
      final health = await localInferenceProvider!.checkHealth();
      if (health.available) {
        final res = await localInferenceProvider!.generate(
          request,
          cancelToken: cancelToken,
        );
        if (res.ok || res.errorCode == AiErrorCode.safetyRefusal) {
          return res;
        }
      }
    }
    return localFallback.generate(request, cancelToken: cancelToken);
  }

  Future<AiResponse> _cacheAndRemember(
    AiRequest req,
    AiResponse res, {
    String engineKey = 'local',
  }) async {
    if (res.ok && cache != null) {
      await cache!.putCached(req, res, engineKey: engineKey);
    }
    if (res.ok && req.idempotencyKey != null) {
      _inFlightOrIdempotent[req.idempotencyKey!] = res;
    }
    return res;
  }
}
