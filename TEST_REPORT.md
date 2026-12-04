# DeadlineSnap — Verification & Test Report

**Test Date:** 2026-12-04  
**Flutter / Dart Toolchain:** Flutter `3.50.1` (`stable`), Dart `3.14.0`, Eclipse Temurin JDK `21.0.13.1+2` (for AGP 9.3.1), Android SDK `36.0.0`, Node.js `v24.14.0`, Chrome `158.0.8127.89`.

## 1. Automated Command Results (Observed)

| Check / Gate | Command | Outcome | Notes / Evidence |
|---|---|---|---|
| **Code Formatting** | `dart format --output=none --set-exit-if-changed lib test integration_test` | **PASS** | `Formatted 56 files (0 changed)` |
| **Static Analyzer** | `flutter analyze` | **PASS** | `No issues found!` |
| **Unit, Contract & Widget Suite** | `flutter test` | **PASS (36/36)** | `test/widget_test.dart` (6), `test/phase3_academic_test.dart` (5), `test/phase4_finance_calc_test.dart` (9), `test/phase5_ai_nlp_test.dart` (10), `test/phase6_sync_security_groups_test.dart` (6) |
| **Website Typecheck & Build** | `npm run typecheck && npm run build` (in `website/`) | **PASS** | `tsc --noEmit` 0 errors; `vite build` output `dist/index.html`, CSS, JS in 132 ms; `npm audit` 0 vulnerabilities |
| **Website Playwright E2E** | `node e2e_verify.mjs` (in `website/`) | **PASS** | Chromium headless against `website/dist`: desktop `1440x900`, mobile `390x844` (0 horizontal overflow), 152-feature search (`Taglish` -> 3/152), SPA fallback route, 0 console/page errors |
| **Flutter Web Release Build** | `flutter build web --release` | **PASS** | Built `build\web` cleanly (JS target; Wasm dry-run skipped by legacy `flutter_secure_storage_web` / `flutter_tts` interop) |
| **Android Release APK Build** | `flutter build apk --release` | **PASS (Debug-Signed)** | Built `build\app\outputs\flutter-apk\app-release.apk` (`121,686,932` bytes / 116.0 MB); SHA-256 `BBFB7735051C61470BB7DBF4018DDB01936435A66F7157BDE1C075854FBF03D2`; `apksigner verify --verbose` verified v2 scheme (debug fallback keystore — awaiting owner keystore for public release) |
| **Flutter Integration Test** | `flutter test integration_test/app_test.dart -d chrome` | **UNSUPPORTED ON TARGET** | Output: `Web devices are not supported for integration tests yet.` (No physical Android device/emulator or complete Windows Desktop C++ toolchain attached) |
| **Android Release AAB** | `flutter build appbundle --release` | **NOT RUN (Blocked on Owner Keystore)** | Deferred until owner supplies private keystore (`android/key.properties`) |
| **Supabase Live RLS Test** | `supabase/tests/rls_verification.sql` | **NOT TESTED LIVE** | SQL verification script authored; no live Supabase instance configured in Zero-Cost offline build |
| **Live Cloud AI Providers** | Gateway live calls | **NOT TESTED LIVE** | Cloud adapters disabled by default; contract tests verified via `MockClient` / stubs |

---

## 2. Physical Hardware Tests — `NOT TESTED` (Manual Checklists)

Because physical Android and iPhone/iPad hardware was not attached during automated execution, mark both hardware suites as **`NOT TESTED`** and complete these manual steps on actual devices:

### A. Physical Android Device Checklist
1. Install owner-signed `app-release.apk` (after configuring `android/key.properties`).
2. Verify cold splash -> onboarding -> dismissible startup notice (`Don't show again` persists across relaunch).
3. Test **Snap > Camera** permission prompt (allow & deny fallback) and on-device **Google ML Kit OCR** on printed announcement + GCash/Maya screenshot.
4. Test **SmartVoice** mic permission & speech recognition + Stop TTS.
5. Verify **Android Home Screen Widget** (`DeadlineSnap`) opens the app on tap.
6. Verify **App Lock** biometrics (`local_auth`) + salted PIN lock.
7. Test airplane-mode offline task/expense creation, backup export/restore, and dark/light theme contrast.

### B. Physical iPhone / iPad Safari PWA Checklist
1. Open the HTTPS deployed Web App URL in **Safari** on iOS/iPadOS.
2. Verify **Share -> Add to Home Screen** installs icon and opens in standalone mode.
3. Load once online, then switch to Airplane Mode and verify app shell, IndexedDB persistence, Calculator, Academic Tasks, and Finance Ledger continue working offline.
4. Confirm honest messaging: no false native iOS widget or closed-browser offline alarm claims; verify Touch Targets & Safe Area insets around Dynamic Island / Home Indicator.
