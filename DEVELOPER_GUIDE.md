# DeadlineSnap — Developer Guide

## Directory Layout
```text
D:\Brad\DeadlineSnap\
├── lib/
│   ├── app/                  # GoRouter registry (app_router.dart) & 5-tab AppShell
│   ├── core/                 # AppConfig, AppTheme/AppColors, GlassCard, AppStrings, FeatureCatalog, AppError
│   ├── data/
│   │   ├── repositories/     # Riverpod providers & EntityListNotifier
│   │   └── storage/          # AppDatabase, SqliteStorageEngine, IndexedDbStorageEngine, conditional factory
│   ├── domain/
│   │   ├── academic/         # SmartPriority, TaskBreak, SmartReschedule, SmartConflict, FreeTime, SM-2, GradeCalculator
│   │   ├── ai/               # AiRouter, ZeroCostPolicyGate, PromptInjectionGuard, PiiRedactor, LocalDeterministicAiEngine
│   │   ├── calculator/       # Recursive-descent SafeCalculatorEngine, UnitConverter, ExpenseSplitCalculator
│   │   ├── finance/          # Exact centavo LedgerAnalyticsEngine, CSV sanitizer, PDF generator
│   │   ├── models/           # Canonical Equatable models + int-centavo Money
│   │   └── nlp/              # EN/FIL/Taglish LanguageIntelligence, SnapMerge, SmartUpdate, AskSnap
│   ├── features/             # Modular UI screens per domain (academic, schedule, learning, finance, savings, calculator, snap, documents, search, groups, security, profile, home, startup)
│   ├── platform/             # Conditional IO/Web OcrAdapter + consent-gated SpeechAdapter
│   └── services/             # GatewayCloudAiProvider, OllamaLocalAdapter, LocalModelManager, SyncAndBackupService
├── supabase/
│   ├── migrations/           # 0001_initial_schema.sql with strict RLS on all tables & storage buckets
│   ├── tests/                # rls_verification.sql
│   └── functions/ai-gateway/ # Deno Edge Function AI gateway
├── cloudflare-worker/        # Alternative Cloudflare Worker AI gateway
├── website/                  # Vite + TypeScript official website & Cloudflare Pages _headers/_redirects
├── integration_test/         # End-to-end Flutter integration test
└── test/                     # Unit, contract & widget test suites
```

## Coding Rules
1. Import `package:material_ui/material_ui.dart` (Flutter `3.50.1` convention) in UI files.
2. Keep `dart:io` and `google_mlkit_text_recognition` strictly behind conditional imports (`if (dart.library.io)`).
3. Never use `double` for peso totals — always `int centavos` via `Money`.
4. Never commit `.env`, `android/key.properties`, keystores, or `assets/donations/`.
5. Run `dart format lib test integration_test`, `flutter analyze`, and `flutter test` before committing.
