# DeadlineSnap — Hybrid Multi-AI Student Life OS

DeadlineSnap is a free, offline-first Flutter/Dart productivity, academic planning, document/OCR, and Philippine peso recordkeeping application for **Android** and **Web / PWA** (installable on Desktop and iPhone/iPad Safari via Add to Home Screen), accompanied by a lightweight Vite + TypeScript official website in [`website/`](website/).

## Key Guarantees
- **Zero-Cost Mode Mandatory by Default (`ZERO_COST_MODE=true`):** Zero subscriptions, zero ads, zero tracking SDKs, and zero mandatory accounts. Guest Mode runs 100% locally.
- **Dual Local Persistence (`v2` Schema):** SQLite (`sqflite`) on Android and IndexedDB (`idb_shim`) on Web with versioned `v1 -> v2` migrations and atomic transactions.
- **Exact Centavo Arithmetic:** All Philippine peso (`PHP`) records, budgets, savings goals, and bill splits use integer centavos (`Money`) — never IEEE-754 floating-point ledger totals.
- **Hybrid Multi-AI Engine:** Built-in deterministic offline intelligence (`LocalDeterministicAiEngine`) generates source-grounded summaries, flashcards, and quizzes with zero API keys. Cloud providers (Gemini, Groq, OpenRouter, Hugging Face, Mistral, OpenAI, Anthropic) stay disabled/blocked by default until an eligible adult administrator configures a server-side gateway (`supabase/functions/ai-gateway` or `cloudflare-worker`) and verifies provider terms.
- **Donation Assets Protection:** Original files in `assets/donations/` remain unmodified, excluded from Git (`.gitignore`), and excluded from public builds (`ENABLE_AUTHORIZED_DONATION_QRS=false`).

## Quick Start
```powershell
flutter pub get
flutter analyze
flutter test
flutter build web --release
flutter build apk --release
```

## Documentation Index
- [PROGRESS_LEDGER.md](PROGRESS_LEDGER.md) — Phase-by-phase build & verification ledger
- [FEATURE_MATRIX.md](FEATURE_MATRIX.md) — Complete 152-module traceability matrix
- [ROUTE_CONTROL_AUDIT.md](ROUTE_CONTROL_AUDIT.md) — Registered routes & control inventory
- [PLATFORM_CAPABILITY_MATRIX.md](PLATFORM_CAPABILITY_MATRIX.md) — Android vs Web vs Safari iOS PWA capabilities
- [AI_ARCHITECTURE.md](AI_ARCHITECTURE.md), [AI_PROVIDER_MATRIX.md](AI_PROVIDER_MATRIX.md), [AI_SETUP.md](AI_SETUP.md), [AI_TEST_REPORT.md](AI_TEST_REPORT.md)
- [INSTALLATION.md](INSTALLATION.md) · [USER_GUIDE.md](USER_GUIDE.md) · [DEVELOPER_GUIDE.md](DEVELOPER_GUIDE.md)
- [SECURITY_REPORT.md](SECURITY_REPORT.md) · [TEST_REPORT.md](TEST_REPORT.md) · [KNOWN_LIMITATIONS.md](KNOWN_LIMITATIONS.md)
- [DEPLOYMENT.md](DEPLOYMENT.md) · [RELEASE_NOTES.md](RELEASE_NOTES.md) · [ASSETS_AND_LICENSES.md](ASSETS_AND_LICENSES.md)
