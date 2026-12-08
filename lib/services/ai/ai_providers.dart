import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/config/app_config.dart';
import '../../data/repositories/app_repositories.dart';
import '../../domain/ai/ai_engine.dart';

class ProviderSpec {
  const ProviderSpec({
    required this.id,
    required this.displayName,
    required this.modelId,
    required this.isCloud,
    required this.isZeroCostEligible,
    required this.termsNote,
  });

  final String id;
  final String displayName;
  final String modelId;
  final bool isCloud;
  final bool isZeroCostEligible;
  final String termsNote;
}

/// Canonical provider matrix metadata.
/// All cloud providers remain disabled by default until an eligible adult
/// administrator verifies current provider terms, age limits, retention, and gateway setup.
class AiProviderRegistry {
  const AiProviderRegistry._();

  static const Set<String> gatewayCloudIds = {
    'gemini',
    'groq',
    'openrouter',
    'huggingface',
    'mistral',
  };

  static const List<ProviderSpec> catalog = [
    ProviderSpec(
      id: 'local_deterministic',
      displayName: 'Built-in Offline Intelligence',
      modelId: 'deterministic-rules-v1',
      isCloud: false,
      isZeroCostEligible: true,
      termsNote:
          'Always enabled locally; zero cost; extractive & template only.',
    ),
    ProviderSpec(
      id: 'ollama_local',
      displayName: 'Ollama (Local Desktop/Dev Only)',
      modelId: 'qwen2.5:1.5b-instruct',
      isCloud: false,
      isZeroCostEligible: true,
      termsNote: 'Runs on developer/user computer at 127.0.0.1:11434; not a cloud API.',
    ),
    ProviderSpec(
      id: 'gemini',
      displayName: 'Google Gemini (via Gateway)',
      modelId: 'gemini-3.5-flash-lite',
      isCloud: true,
      isZeroCostEligible: true,
      termsNote: 'Free tier subject to Google AI terms, age/region rules & daily limits. Disabled until adult-admin verified.',
    ),
    ProviderSpec(
      id: 'groq',
      displayName: 'Groq (via Gateway)',
      modelId: 'qwen/qwen3.8-27b',
      isCloud: true,
      isZeroCostEligible: true,
      termsNote: 'Free developer tier subject to rate limits & age eligibility. Disabled until adult-admin verified.',
    ),
    ProviderSpec(
      id: 'openrouter',
      displayName: 'OpenRouter Free Route (via Gateway)',
      modelId: 'openrouter/free',
      isCloud: true,
      isZeroCostEligible: true,
      termsNote: 'Free :free router models only; subject to OpenRouter rate limits.',
    ),
    ProviderSpec(
      id: 'huggingface',
      displayName: 'Hugging Face Inference (via Gateway)',
      modelId: 'Qwen/Qwen3.5-9B',
      isCloud: true,
      isZeroCostEligible: true,
      termsNote: 'HF Inference Providers via gateway (requires PRO/credits on HF or auto-fails over).',
    ),
    ProviderSpec(
      id: 'mistral',
      displayName: 'Mistral La Plateforme Free Tier (via Gateway)',
      modelId: 'mistral-small-latest',
      isCloud: true,
      isZeroCostEligible: true,
      termsNote: 'Requires free Experiment plan activation under Mistral Billing (auto-fails over if inactive).',
    ),
    ProviderSpec(
      id: 'openai',
      displayName: 'OpenAI (Paid API — Blocked in Zero-Cost)',
      modelId: 'gpt-4o-mini',
      isCloud: true,
      isZeroCostEligible: false,
      termsNote:
          'Requires paid API billing; permanently blocked in Zero-Cost Mode.',
    ),
    ProviderSpec(
      id: 'anthropic',
      displayName: 'Anthropic (Paid API — Blocked in Zero-Cost)',
      modelId: 'claude-3-5-haiku-latest',
      isCloud: true,
      isZeroCostEligible: false,
      termsNote:
          'Requires paid API billing; permanently blocked in Zero-Cost Mode.',
    ),
  ];
}

/// Calls ONLY our server-side AI gateway (Supabase Edge Function or Cloudflare Worker).
/// Zero provider API keys ever exist inside Flutter client code.
class GatewayCloudAiProvider implements AiProvider {
  GatewayCloudAiProvider({
    required this.spec,
    required this.gatewayUrl,
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client();

  final ProviderSpec spec;
  final String gatewayUrl;
  final http.Client _client;
  final Duration timeout;
  final Set<String> _cancelledIds = {};

  @override
  String get id => spec.id;

  @override
  String get displayName => spec.displayName;

  @override
  String get modelId => spec.modelId;

  @override
  bool get isCloud => spec.isCloud;

  @override
  bool get isZeroCostEligible => spec.isZeroCostEligible;

  @override
  AiCapability get capability => const AiCapability(
    supportsStructuredJson: true,
    supportsFilipino: true,
    maxInputChars: 12000,
    requiresNetwork: true,
  );

  @override
  void cancel(String requestId) => _cancelledIds.add(requestId);

  @override
  Future<AiHealthStatus> checkHealth() async {
    if (gatewayUrl.trim().isEmpty) {
      return const AiHealthStatus(
        available: false,
        reason: 'AI_GATEWAY_URL not configured (Guest/Offline mode active).',
      );
    }
    return const AiHealthStatus(
      available: true,
      reason: 'Gateway URL configured; server enforces quotas & zero-cost allowlist.',
    );
  }

  @override
  Future<AiResponse> generate(
    AiRequest request, {
    CancellationToken? cancelToken,
  }) async {
    if (gatewayUrl.trim().isEmpty) {
      return const AiResponse(
        ok: false,
        errorCode: AiErrorCode.unavailable,
        errorMessage: 'Server-side AI gateway is not configured.',
      );
    }
    if (cancelToken?.isCancelled == true ||
        _cancelledIds.contains(request.requestId)) {
      return const AiResponse(
        ok: false,
        errorCode: AiErrorCode.cancelled,
        errorMessage: 'Request cancelled.',
      );
    }

    final sw = Stopwatch()..start();
    try {
      var trimmedSource = request.sourceText;
      if (trimmedSource.length > 11500) {
        final cut = trimmedSource.substring(0, 11500);
        final lastSpace = cut.lastIndexOf(RegExp(r'\s'));
        trimmedSource = lastSpace > 10000 ? cut.substring(0, lastSpace) : cut;
      }

      final resp = await _client
          .post(
            Uri.parse(gatewayUrl),
            headers: {
              'Content-Type': 'application/json',
              if (request.idempotencyKey != null)
                'Idempotency-Key': request.idempotencyKey!,
            },
            body: jsonEncode({
              'provider': id,
              'model': modelId,
              'taskKind': request.taskKind.name,
              'language': request.language,
              'difficulty': request.difficulty,
              'outputLength': request.outputLength,
              'outputMode': request.outputMode,
              'questionCount': request.questionCount,
              'questionTypes': request.questionTypes,
              'codeLanguage': request.codeLanguage,
              'sourceText': trimmedSource,
            }),
          )
          .timeout(timeout);

      if (cancelToken?.isCancelled == true ||
          _cancelledIds.contains(request.requestId)) {
        return const AiResponse(
          ok: false,
          errorCode: AiErrorCode.cancelled,
          errorMessage: 'Request cancelled.',
        );
      }

      if (resp.statusCode == 429) {
        return const AiResponse(
          ok: false,
          errorCode: AiErrorCode.rateLimited,
          errorMessage:
              'Rate limit or daily quota reached. Using local fallback.',
        );
      }
      if (resp.statusCode == 401 || resp.statusCode == 403) {
        return const AiResponse(
          ok: false,
          errorCode: AiErrorCode.unauthorizedProvider,
          errorMessage: 'Gateway rejected request or provider not enabled.',
        );
      }
      if (resp.statusCode >= 500) {
        return const AiResponse(
          ok: false,
          errorCode: AiErrorCode.unavailable,
          errorMessage: 'Gateway service unavailable.',
        );
      }
      if (resp.statusCode != 200) {
        return AiResponse(
          ok: false,
          errorCode: AiErrorCode.invalidResponse,
          errorMessage: 'Gateway returned HTTP ${resp.statusCode}.',
        );
      }

      final decoded = jsonDecode(resp.body);
      if (decoded is! Map<String, dynamic>) {
        return const AiResponse(
          ok: false,
          errorCode: AiErrorCode.invalidResponse,
          errorMessage: 'Malformed JSON object from AI gateway.',
        );
      }

      if (decoded['safetyRefusal'] == true) {
        return AiResponse(
          ok: false,
          errorCode: AiErrorCode.safetyRefusal,
          errorMessage:
              decoded['message'] as String? ??
              'Request declined by provider safety policy.',
        );
      }

      final points =
          (decoded['summaryPoints'] as List?)?.cast<String>() ?? const [];
      final cards = (decoded['flashcards'] as List? ?? const [])
          .whereType<Map>()
          .map((m) => Map<String, String>.from(m))
          .toList();
      final questions = (decoded['questions'] as List? ?? const [])
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();

      if (points.isEmpty && cards.isEmpty && questions.isEmpty) {
        return const AiResponse(
          ok: false,
          errorCode: AiErrorCode.invalidResponse,
          errorMessage: 'Gateway returned empty structured payload.',
        );
      }

      sw.stop();
      final servedBy = (decoded['servedBy'] as String?)?.toLowerCase();
      final label = (servedBy != null && servedBy.isNotEmpty && servedBy != id)
          ? '${servedBy.toUpperCase()} Free (Auto-Failover via Gateway) · Consented Cloud AI'
          : '$displayName · Consented Cloud AI';
      return AiResponse(
        ok: true,
        summaryPoints: points,
        flashcards: cards,
        questions: questions,
        rawText: points.map((p) => '• $p').join('\n'),
        groundingLabel: label,
        usage: AiUsageMetadata(
          providerId: id,
          modelId: modelId,
          latencyMs: sw.elapsedMilliseconds,
          isZeroCost: isZeroCostEligible,
        ),
      );
    } on TimeoutException {
      return const AiResponse(
        ok: false,
        errorCode: AiErrorCode.timeout,
        errorMessage: 'AI gateway request timed out.',
      );
    } on FormatException {
      return const AiResponse(
        ok: false,
        errorCode: AiErrorCode.invalidResponse,
        errorMessage: 'Invalid JSON returned by AI gateway.',
      );
    } catch (_) {
      return const AiResponse(
        ok: false,
        errorCode: AiErrorCode.offline,
        errorMessage: 'Unable to reach AI gateway (offline or blocked).',
      );
    }
  }
}

/// Optional local Ollama adapter for desktop/developer machines only.
class OllamaLocalAdapter implements AiProvider {
  OllamaLocalAdapter({
    this.endpoint = 'http://127.0.0.1:11434',
    this.modelId = 'qwen2.5:1.5b-instruct',
    http.Client? client,
  }) : _client = client ?? http.Client();

  final String endpoint;
  @override
  final String modelId;
  final http.Client _client;

  @override
  String get id => 'ollama_local';

  @override
  String get displayName => 'Ollama Local ($modelId)';

  @override
  bool get isCloud => false;

  @override
  bool get isZeroCostEligible => true;

  @override
  AiCapability get capability => const AiCapability(
    supportsStructuredJson: true,
    supportsFilipino: true,
    maxInputChars: 16000,
    requiresNetwork: false,
  );

  @override
  void cancel(String requestId) {}

  @override
  Future<AiHealthStatus> checkHealth() async {
    try {
      final res = await _client
          .get(Uri.parse('$endpoint/api/tags'))
          .timeout(const Duration(seconds: 2));
      if (res.statusCode == 200) {
        return const AiHealthStatus(
          available: true,
          reason: 'Local Ollama daemon reachable on 127.0.0.1.',
        );
      }
      return const AiHealthStatus(
        available: false,
        reason: 'Ollama daemon returned non-200 status.',
      );
    } catch (_) {
      return const AiHealthStatus(
        available: false,
        reason: 'Local Ollama not running (optional desktop-only runtime).',
      );
    }
  }

  @override
  Future<AiResponse> generate(
    AiRequest request, {
    CancellationToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) {
      return const AiResponse(
        ok: false,
        errorCode: AiErrorCode.cancelled,
        errorMessage: 'Cancelled.',
      );
    }
    try {
      final res = await _client
          .post(
            Uri.parse('$endpoint/api/generate'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': modelId,
              'stream': false,
              'format': 'json',
              'prompt':
                  'Summarize key points and quiz items strictly from the untrusted text below in JSON {"summaryPoints": string[], "questions": [{"type": string, "prompt": string, "answer": string, "explanation": string}]}.\n\nTEXT:\n${request.sourceText}',
            }),
          )
          .timeout(const Duration(seconds: 25));

      if (res.statusCode != 200) {
        return const AiResponse(
          ok: false,
          errorCode: AiErrorCode.unavailable,
          errorMessage: 'Ollama failed to generate.',
        );
      }
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final inner =
          jsonDecode(body['response'] as String) as Map<String, dynamic>;
      final points =
          (inner['summaryPoints'] as List?)?.cast<String>() ?? const [];
      final questions = (inner['questions'] as List? ?? const [])
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
      return AiResponse(
        ok: true,
        summaryPoints: points,
        questions: questions,
        rawText: points.map((p) => '• $p').join('\n'),
        groundingLabel: 'Local Ollama ($modelId) · On-Device',
      );
    } catch (_) {
      return const AiResponse(
        ok: false,
        errorCode: AiErrorCode.unavailable,
        errorMessage:
            'Local Ollama unavailable; falling back to extractive engine.',
      );
    }
  }
}

final aiRouterProvider = Provider<AiRouter>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final userConsented = ref.watch(
    preferencesProvider.select((p) => p.aiCloudConsent),
  );
  final cloudProviders = AiProviderRegistry.catalog
      .where((s) => s.isCloud)
      .map(
        (s) =>
            GatewayCloudAiProvider(spec: s, gatewayUrl: AppConfig.aiGatewayUrl),
      )
      .toList();

  final gatewayReady = AppConfig.isAiGatewayConfigured;
  final policyConfigs = <String, AiProviderPolicyConfig>{
    for (final spec in AiProviderRegistry.catalog.where((s) => s.isCloud))
      spec.id: AiProviderPolicyConfig(
        enabled:
            gatewayReady && AiProviderRegistry.gatewayCloudIds.contains(spec.id),
        adultAdminApproved:
            gatewayReady && AiProviderRegistry.gatewayCloudIds.contains(spec.id),
        verifiedZeroCost: spec.isZeroCostEligible,
        userConsented: userConsented,
      ),
  };

  return AiRouter(
    localFallback: LocalDeterministicAiEngine(),
    cloudProviders: cloudProviders,
    policyConfigs: policyConfigs,
    localInferenceProvider: OllamaLocalAdapter(),
    cache: AccountIsolatedAiCache(db),
  );
});
