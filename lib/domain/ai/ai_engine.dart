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
    final digest = sha256
        .convert(
          utf8.encode(
            '$accountId|$engineKey|${req.taskKind.name}|${req.language}|${req.difficulty}|${req.sourceText}',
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

    final sentences = clean
        .split(RegExp(r'(?<=[.!?])\s+|\n+'))
        .map((s) => s.trim())
        .where((s) => s.length >= 12)
        .toList();

    final maxPoints = request.outputLength == 'short'
        ? 3
        : (request.outputLength == 'detailed' ? 10 : 6);
    final summaryPoints = (sentences.isEmpty ? [clean] : sentences)
        .take(maxPoints)
        .toList();

    final flashcards = <Map<String, String>>[];
    final questions = <Map<String, dynamic>>[];
    final seenPrompts = <String>{};

    for (int i = 0; i < summaryPoints.length; i++) {
      final s = summaryPoints[i];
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

      if (questions.length < request.questionCount) {
        final mode = i % 5;
        late final Map<String, dynamic> q;
        switch (mode) {
          case 0:
            q = {
              'type': 'Multiple Choice',
              'prompt':
                  'Which keyword completes: "${s.replaceFirst(kw, '_____')}"?',
              'options': [kw, 'None of the above', 'Unverified term', 'Skip'],
              'answer': kw,
              'explanation': 'Grounded in source line ${i + 1}.',
              'sourceRef': 'Line ${i + 1}',
            };
          case 1:
            q = {
              'type': 'True/False',
              'prompt': 'According to your notes: "$s"',
              'options': ['True', 'False'],
              'answer': 'True',
              'explanation': 'Directly extracted from source line ${i + 1}.',
              'sourceRef': 'Line ${i + 1}',
            };
          case 2:
            q = {
              'type': 'Identification',
              'prompt':
                  'Identify the key word: "${s.replaceFirst(kw, '_____')}"',
              'answer': kw,
              'explanation': 'Extracted verbatim from source line ${i + 1}.',
              'sourceRef': 'Line ${i + 1}',
            };
          case 3:
            final enumWords = words.take(3).join(', ');
            q = {
              'type': 'Enumeration',
              'prompt': 'List key terms appearing in source line ${i + 1}.',
              'answer': enumWords.isEmpty ? kw : enumWords,
              'explanation': 'Based strictly on source line ${i + 1}.',
              'sourceRef': 'Line ${i + 1}',
            };
          default:
            q = {
              'type': 'Situational',
              'prompt':
                  'If applying "$s" in an exam/lab scenario, which concept applies?',
              'answer': kw,
              'explanation':
                  'Grounded in source line ${i + 1}. Verify context.',
              'sourceRef': 'Line ${i + 1}',
            };
        }
        if (seenPrompts.add(q['prompt'] as String)) {
          questions.add(q);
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
