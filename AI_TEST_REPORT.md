# DeadlineSnap — AI Test Report

**Verification Date:** 2026-12-04  
**Command:** `flutter test test/phase5_ai_nlp_test.dart -r expanded` (run as part of full suite: 30/30 tests passed, 0 analyzer issues)

## 1. Test Scope & Results Summary
All tests below ran using deterministic unit & contract tests (`MockClient` / `_StubCloudProvider` / `InMemoryAppDatabase`). **No live external cloud AI API integration tests were performed**, because Zero-Cost Mode keeps all cloud providers disabled until an adult administrator verifies terms and supplies server-side gateway secrets.

| Acceptance Gate | Test Case | Result | Evidence |
|---|---|---|---|
| Offline first launch / no keys | `Offline first launch with no keys falls back cleanly to local deterministic` | **PASS** | Generated 2 extractive points + structured quiz questions offline |
| Zero-cost fail-closed | `Zero-Cost Policy Gate blocks paid providers & unverified providers fail-closed` | **PASS** | `openai` blocked with `AiErrorCode.zeroCostBlocked`; `callCount == 0` |
| Safety refusal preservation | `Safety refusal is NEVER retried on another provider` | **PASS** | Returned `AiErrorCode.safetyRefusal`; secondary `groq` `callCount == 0` |
| Quota, consent, cancel & idempotency | `Quota exhaustion, consent withdrawal, cancellation & idempotency enforced` | **PASS** | Duplicate idempotency key cached (`callCount == 1`); 2nd call hit `quotaExceeded`; `CancellationToken` returned `cancelled` |
| Timeout, malformed JSON, 429 & PII | `Gateway handles timeout, malformed JSON, 429 rate-limit & PII redaction` | **PASS** | Invalid JSON -> `invalidResponse`; HTTP 429 -> `rateLimited`; email/PH phone/account redaction verified |
| Prompt injection & cache isolation | `Prompt injection neutralized and AI cache isolated per account` | **PASS** | Directives replaced with `[REDACTED-UNTRUSTED-DIRECTIVE]`; `acct-A` cache invisible to `acct-B`; per-account delete verified |
| Local model RAM/storage/checksum | `LocalModelManager checks consent, RAM, storage & SHA-256 checksum` | **PASS** | Missing consent & low RAM rejected; SHA-256 mismatch rejected |
| EN/FIL/Taglish & source accuracy | `Parses Taglish announcement, ambiguous dates, amounts, SmartMerge & SmartUpdate` | **PASS** | Extracted `"Ipasa bukas ₱150.50"`, flagged `05/06/2026` ambiguous date, merged lines, detected task update |
| Grounded AskSnap & VoiceFinance | `AskSnap answers strictly from stored data & VoiceFinance parses Taglish` | **PASS** | `"Gumastos ng 85.50 sa lunch"` -> `8550` centavos `Food`; empty ledger reported `₱0.00` without fabrication |
| Live Cloud API Calls | — | **NOT TESTED** | No live provider keys configured in Zero-Cost Mode default |
