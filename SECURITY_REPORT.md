# DeadlineSnap — Security & Privacy Audit Report

**Audit Date:** 2026-12-04  
**Scope:** Flutter/Dart client (`lib/`), Android configuration (`android/`), Web/Website (`web/`, `website/`), Supabase SQL/Edge Function (`supabase/`), Cloudflare Worker (`cloudflare-worker/`), Git history, and built release artifacts (`build/web`, `build/app/outputs/flutter-apk/app-release.apk`).

## 1. Secrets & Private Asset Isolation
- **Git & Repo Audit:** Verified via `git log --all --stat -- 'assets/donations/*' '*.jks' '*.keystore' 'android/key.properties' '.env'` — **0** matches.
- **Donation Asset Integrity:** Original files in `assets/donations/` remain untouched and byte-identical:
  - `gcash_qr.webp`: `E6F2DF0C09882FC02AFE8524B6B7F67445D557B2891E607868EBB18DABE453FE`
  - `gotyme_qr.png`: `CCB8411E393759154C3C8961E1284F5DF2139976234C250AC083AE739C6EE488`
  - `maya_qr.webp`: `0407E562D67F887AFB93E47B3FE21E517A7F75C4EEABD72980F065DF69F45235`
- **Build Artifact Audit:**
  - `build/web`: **0** files matching `gcash|maya|gotyme|donation`.
  - `build/app/outputs/flutter-apk/app-release.apk`: **0** ZIP entries matching `donation|gcash|maya|gotyme`.
  - `AppConfig.enableAuthorizedDonationQrs` defaults to `false`; UI renders `assets/placeholders/support_qr_placeholder.png`.

## 2. Hybrid AI & Gateway Security
- **Zero Client AI Keys:** `GatewayCloudAiProvider` calls only `AI_GATEWAY_URL`. Zero provider secrets exist in Dart/Flutter, Web JS, or Android APK bundles.
- **Fail-Closed Zero-Cost Mode:** `ZeroCostPolicyGate` and both server-side gateways (`supabase/functions/ai-gateway/index.ts`, `cloudflare-worker/src/index.ts`) fail closed when `ADULT_ADMIN_VERIFIED !== "true"` or `ZERO_COST_MODE === "true"` with non-allowlisted/paid providers (`openai`, `anthropic`).
- **Prompt Injection & PII Redaction:** `PromptInjectionGuard` neutralizes directive overrides in untrusted text; `PiiRedactor` strips email addresses, PH mobile numbers, and long numeric account IDs before approved cloud transmission.
- **Safety Refusal Integrity:** `AiRouter` returns `AiErrorCode.safetyRefusal` immediately without retrying across other providers.
- **Account-Isolated AI Cache:** `AccountIsolatedAiCache` keys entries by `accountId` + SHA-256 prompt digest.

## 3. Cloud & Local Storage Security
- **Supabase RLS (`supabase/migrations/0001_initial_schema.sql`):** Row-Level Security enabled on `profiles`, `user_records`, `groups`, `group_members`, `group_invites`, `group_items`, and `storage.objects` (`receipts`, `announcements`, `documents`, `backups` buckets). Verification SQL provided in `supabase/tests/rls_verification.sql`.
- **Android Manifest (`android/app/src/main/AndroidManifest.xml`):** Requests only `INTERNET`, `CAMERA`, `RECORD_AUDIO`, `POST_NOTIFICATIONS`; sets `android:allowBackup="false"`. Zero contacts, SMS, location, accessibility, or background recording permissions.
- **Website Security Headers (`website/public/_headers`):** Strict `Content-Security-Policy`, `X-Frame-Options: DENY`, `X-Content-Type-Options: nosniff`, `Referrer-Policy: strict-origin-when-cross-origin`, and `Permissions-Policy: camera=(), microphone=(), geolocation=()`.
- **Input & Export Hardening:**
  - CSV exports escape leading `=`, `+`, `-`, `@`, `\t` to neutralize spreadsheet formula injection.
  - Backups verify SHA-256 and schema version (`<= currentVersion`) and support AES-CBC passphrase encryption before restore preview.
  - `SafeCalculatorEngine` uses a pure recursive-descent parser (no dynamic `eval`).
  - `AppLockService` hashes PINs with per-PIN cryptographic random salt + SHA-256.

## 4. Artifact Signing & Vulnerability Scan Status
- **Website (`npm install` / `npm audit`):** `found 0 vulnerabilities` across 16 audited packages.
- **Android APK Signature:** `apksigner verify --verbose` returned `Verifies` (APK Signature Scheme v2, 1 signer). **Important:** Because owner `android/key.properties` is not yet configured outside Git, `app-release.apk` is signed with the Gradle **debug fallback certificate** and MUST NOT be published to Google Play or public GitHub Releases until re-signed with the owner's private release keystore.
- **Honest Non-Guarantees:** Passing static analysis, `apksigner`, and `npm audit` does not guarantee zero malware or zero vulnerabilities in third-party binaries or future dependency updates.
