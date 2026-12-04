# DeadlineSnap — Hybrid Multi-AI Architecture

## 1. Core Principles
- **Zero-Cost Mode Mandatory Default (`ZERO_COST_MODE=true`):** Paid providers (OpenAI, Anthropic, or unverified tiers) are fail-closed blocked in code (`ZeroCostPolicyGate` and server gateways).
- **Offline-First & Local Intelligence:** `LocalDeterministicAiEngine` provides built-in extractive summarization, keyword flashcards, and schema-validated quiz generation (MCQ, True/False, Identification, Enumeration, Situational) with zero API keys or network. It is always honestly labeled as extractive/template intelligence, never presented as a general-purpose LLM.
- **No Client-Side API Secrets:** Cloud adapters (`GatewayCloudAiProvider`) communicate solely with our server-side AI gateway (`supabase/functions/ai-gateway/index.ts` or `cloudflare-worker/src/index.ts`). Zero provider secrets exist in Flutter, JS bundles, APKs, or Git.
- **Safety Refusal Preservation:** `AiRouter` NEVER retries an `AiErrorCode.safetyRefusal` across other providers to bypass safety safeguards.
- **Destination Consent:** `AiRouter` never silently switches an explicitly consented cloud provider destination to a different cloud provider; if the authorized provider fails transiently, it falls back safely to local intelligence.
- **Untrusted Document Isolation:** `PromptInjectionGuard` neutralizes prompt-injection directives in imported documents before processing, and `PiiRedactor` strips email addresses, PH mobile numbers, and long numeric account IDs prior to approved cloud calls.
- **Account-Isolated Cache:** `AccountIsolatedAiCache` namespaces cached outputs by `accountId` and supports per-account deletion.

## 2. Routing Flow (`AiRouter`)
1. Check `CancellationToken` -> return `AiErrorCode.cancelled` if set.
2. Check idempotency map (`idempotencyKey`) and `AccountIsolatedAiCache`.
3. If `AiOperationMode.offlineOnly`, run optional local runtime (`OllamaLocalAdapter` if healthy) or `LocalDeterministicAiEngine`.
4. Otherwise, if an `authorizedCloudDestinationId` is explicitly consented and passes `ZeroCostPolicyGate` (online + zero-cost verified + adult-admin approved + user consented + within daily quota), sanitize/redact input and call `GatewayCloudAiProvider`.
5. On `safetyRefusal` or `cancelled`, return immediately without fallback. On transient cloud unavailability in `smartHybrid` mode, fall back cleanly to local intelligence.
