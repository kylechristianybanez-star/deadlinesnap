# DeadlineSnap v1.0.0+1 — Release Notes

**Release Date:** 2026-12-04  
**Targets:** Android (`APK` built; `AAB` awaiting owner release keystore) & Web / Progressive Web App (Desktop + iPhone/iPad Safari Add to Home Screen)

## Highlights
- **Complete 152-Module Student Life OS:** Unified 5-tab navigation (`Home`, `Academic`, `Snap`, `Finance`, `Profile`) plus desktop adaptive `NavigationRail` and searchable Tools Hub.
- **Offline-First Persistence (`v2` Schema):** Native SQLite (`sqflite`) on Android and IndexedDB (`idb_shim`) on Web with versioned `v1 -> v2` migrations and atomic transactions.
- **Exact Centavo Peso Ledger & Safe Calculator:** Integer centavo accounting (`Money`), non-double-counted savings transfers, duplicate expense detector, formula-safe CSV & PDF reports, and custom recursive-descent scientific calculator with Split & Save and exact centavo bill splitting.
- **Capture, OCR, Voice & Document Suite:** Android ML Kit OCR + Web Tesseract WASM bridge with manual fallback, consent-gated Speech-to-Text & TTS Stop, SnapMerge, SmartUpdate, SnapPDF, PDF Merge/Split, File Compression, Smart File Naming, and irreversible SmartPrivacy manual redaction.
- **Zero-Cost Hybrid Multi-AI Engine:** Built-in offline extractive reviewer/flashcard/quiz generator works with zero API keys; cloud adapters stay disabled behind server-side gateways (`supabase/functions/ai-gateway`, `cloudflare-worker`) until verified by an eligible adult administrator.
- **Security & Privacy:** Salted SHA-256 App Lock PIN (+ Android biometrics), least-privilege Android permissions, strict Supabase RLS policies across all tables and storage buckets, SHA-256/AES local backups, and disabled-by-default donation QRs (`ENABLE_AUTHORIZED_DONATION_QRS=false`).
