# DeadlineSnap — Platform Capability Matrix

This document defines the exact runtime capabilities, storage engines, hardware/OS dependencies, and honest platform limitations across **Android**, **Desktop Web / PWA**, and **iPhone / iPad Safari PWA**.

## 1. Platform Support Matrix

| Capability | Android (Signed APK / AAB) | Desktop Browser / PWA | iPhone / iPad (Safari PWA) | Notes & Honest Fallback |
|---|---|---|---|---|
| **Distribution Format** | Signed APK (GitHub Releases) & optional AAB (Google Play) | HTTPS Web App + Installable PWA | Safari "Add to Home Screen" PWA | Native iOS (`.ipa`) is NOT offered without macOS/Xcode & Apple Developer Program authorization. |
| **Offline Persistence** | SQLite (`sqflite` + FTS5/indexed tables, WAL, transactions) | IndexedDB (`idb_shim` with versioned upgrades) | IndexedDB (`idb_shim` with versioned upgrades) | Both implement the identical `AppDatabase` repository interface. Safari may evict storage if unused for extended periods; local JSON backup export is built in. |
| **Offline App Shell** | Full native binary | Service worker precache after first visit | Service worker precache after first visit | Requires one successful initial online visit on web/PWA to cache shell & assets. |
| **Camera Capture (#1, #45)** | Native camera & gallery via `image_picker` | File input / `getUserMedia` where supported by browser | Safari camera input (`image_picker` web) / photo library | Requires explicit user tap (just-in-time permission). Gallery/file upload fallback always available. |
| **Local OCR (#2, #3, #23, #45, #46)** | On-device Google ML Kit Text Recognition (`google_mlkit_text_recognition`) | Local Tesseract.js WASM worker (`web/ocr_worker.js`) with cached language data | Local Tesseract.js WASM worker (memory-constrained on older iOS) | Manual text paste & editable field entry always available if OCR fails, image is blurry, or WASM memory is insufficient. |
| **Speech-to-Text (#6, #47)** | Device/OS speech service via `speech_to_text` (disclosure & consent) | Web Speech API (Chrome/Edge supported; Firefox/some browsers unsupported) | Limited/inconsistent in Safari PWA | Explicit online-processing consent prompt shown first; full manual typing fallback always available. |
| **Text-to-Speech (#8)** | Native TTS via `flutter_tts` | Web Speech Synthesis API | Web Speech Synthesis API | Includes Stop button and silent visual display fallback. |
| **Notifications & Reminders (#18, #66)** | Native scheduled notifications (`flutter_local_notifications` + `timezone`) | In-app reminders + Browser Notification API while browser/tab active | Limited Web Push (requires iOS 16.4+ Home Screen PWA + push server) | Closed-browser offline alarms are NOT promised on web/iOS PWA. In-app reminder queue always works. |
| **App Lock (#131)** | Native Biometrics / Device Credentials (`local_auth`) + Salted PIN | Salted local PIN lock (stored in browser storage) | Salted local PIN lock (stored in browser storage) | Browser storage/DevTools can be cleared by the device owner; web App Lock is documented as a convenience privacy screen, not hardware-backed enclave security. |
| **Secure Storage (#133)** | Android Keystore-backed `flutter_secure_storage` | Web Crypto / `localStorage` fallback (documented limitation) | Web Crypto / `localStorage` fallback (documented limitation) | No AI provider API keys or service-role secrets are ever stored in any client build. |
| **Home Screen Widgets (#118)** | Native Android `AppWidgetProvider` (`DeadlineSnapWidgetProvider`) | PWA Manifest Shortcuts (`shortcuts` array) + customizable dashboard | Safari Home Screen icon + in-app dashboard | No false claims of native iOS WidgetKit support. |
| **Share Target (#10)** | Android `ACTION_SEND` intent filter (text/images) | Web Share Target (Chromium PWA where supported) | Manual share/paste fallback | Always provides in-app paste & file import fallback. |
| **PDF Generation & Merge/Split (#88–90)** | Pure Dart `pdf` + `printing` + `image` | Pure Dart `pdf` + `printing` + `image` | Pure Dart `pdf` + `printing` + `image` | Runs 100% locally on all platforms; size-bounded to avoid browser tab OOM. |
| **QR Scan & Generate (#79, #86, #146)** | `mobile_scanner` + `qr_flutter` | `mobile_scanner` (HTTPS camera) / image upload + `qr_flutter` | Safari HTTPS camera / image upload + `qr_flutter` | Manual invite code entry and JSON file import/export always available alongside QR. |
| **Optional Cloud Sync & Groups (#78–87, #98–107)** | Supabase Free Tier (HTTPS + RLS) when configured & online | Supabase Free Tier (HTTPS + RLS) when configured & online | Supabase Free Tier (HTTPS + RLS) when configured & online | Guest Mode works 100% locally with zero Supabase credentials. |
| **Hybrid Multi-AI Engine** | Local deterministic + optional local/server-gateway providers | Local deterministic + optional server-gateway providers | Local deterministic + optional server-gateway providers | Zero-Cost Mode is mandatory default; all cloud providers disabled until adult-admin verified. |

## 2. Explicit Non-Claims
- **No native iOS `.ipa` binary** in this release (requires macOS + Xcode + Apple Developer enrollment).
- **No closed-browser offline web alarms** (browser platform limitation).
- **No automatic payment verification or bank/e-wallet API integration** (GCash/Maya/GoTyme scanners parse user-imported screenshots locally as editable drafts only).
- **No guaranteed malware-free or 100% PII redaction claims** (manual redaction review + documented security scanning only).
