# DeadlineSnap — Hybrid Multi-AI Student Life OS
## Master implementation prompt for Google Antigravity Neon 4

Act as the senior full-stack Flutter engineer, UX designer, QA engineer and security reviewer for this project. Build a complete, maintainable student productivity and personal recordkeeping application, not a mockup. Work in the currently opened DeadlineSnap folder. Inspect existing files first, preserve the original donation screenshots, and never modify GastosFlow or unrelated projects. Inspect Flutter, Dart, Git, Android SDK, Java and browser tooling using flutter doctor -v and appropriate version commands. Reuse installed tools; install missing free dependencies only with appropriate permission. Do not purchase services, expose secrets, bypass security controls or execute destructive operations without approval. Use incremental commits and a progress ledger so work can resume across agent sessions. Do not stop at planning: implement, test, fix and document each phase. Ask only for essential credentials, authorization or unavailable hardware; continue independent work while blocked.

## Exact project workspace (Windows)

The existing project root is `D:\Brad\DeadlineSnap`. Open this exact folder in VS Code/Antigravity and perform all project implementation there. Verify the current working directory before creating or modifying files. In PowerShell, use `Set-Location -LiteralPath 'D:\Brad\DeadlineSnap'` if necessary. Inspect existing files and donation assets before initialization. Do not create a nested DeadlineSnap folder, overwrite existing work, or modify GastosFlow or other directories. If the path is unavailable, report the blocker and request clarification rather than silently creating a project elsewhere. Keep source code, project documentation and build outputs within this workspace, except normal authorized SDK/tool caches and secure credential storage.

## Product and platform contract

Build a shared Flutter/Dart application for Android and web, plus a responsive official landing/download website (lightweight HTML/CSS/TypeScript is acceptable). Android gets a signed release APK and optional AAB. iPhone/iPad get an installable Safari PWA, not an APK or falsely advertised native iOS app. Desktop gets browser/PWA access. Native iOS is a future optional target requiring macOS/Xcode and appropriate distribution authorization. Use platform adapters and feature detection rather than assuming every Flutter plugin supports web. Select compatible maintained packages and lock versions. Prefer straightforward, readable, modular code, separate UI, domain, repositories, storage, services and platform adapters. Keep one canonical business logic layer.

Target zero additional recurring cost within free-tier limits: Cloudflare Pages for web, GitHub Releases for approved public APKs, optional Supabase free tier for auth/database/realtime/storage. Never enable automatic paid upgrades. Document quotas, fallback and setup. No subscriptions, advertisements, premium gates, sale of data or mandatory accounts. Zero-Cost Mode is mandatory by default. Implement the hybrid multi-provider AI architecture below; no paid requests or mandatory API keys. Local deterministic parsing and template generation must remain available and must never be presented as a general-purpose LLM. Guest mode must work without cloud configuration. Use SQLite native and IndexedDB web with versioned migrations, repository interfaces and transactional writes. Use service worker, manifest, local icons and cached application shell/assets/OCR models for offline web after initial successful setup. Test cache updates, storage eviction, quota and backup recovery. Do not cache private authenticated responses indiscriminately. Native notifications and web push have different capabilities: disclose limitations, provide in-app reminders and optional supported online push, never promise closed-browser offline alarms. Speech recognition depends on browser/device/language availability; disclose online processing and ask consent, offer typing fallback. Camera/mic only on explicit action. HTTPS required on deployed web.

## UX and navigation

Five bottom tabs: Home, Academic, Snap, Finance, Profile. On desktop use adaptive sidebar and spacious layout. Home shows academic/financial summary, upcoming deadlines and four quick actions Scan, Voice, Calculator, Tools. Academic contains tasks, schedule, reviewer, grades, groups, focus. Snap contains camera, gallery, voice, documents, receipts, QR. Finance contains expenses, savings, income, calculator, analytics, budget. Profile contains settings, appearance, security, backup, help and support. Use contextual add actions, searchable tools, favorites and bottom sheets; do not create 152 separate navigation buttons. Every visible control must work or clearly explain an actual platform limitation. Maintain back navigation, deep links, refresh handling and unknown-route recovery. Use meaningful labels, placeholders, examples and contextual guidance in English and Filipino, support Taglish parsing, locale-aware dates/currency and accessible text. Never claim support for every language without testing.

Visual system: Deep Space #080C18, Midnight #121B30, Violet #7C3AED, Cyan #22D3EE, Emerald #34D399, Amber #FBBF24, Coral #FB7185, Ice #F8FAFC. Bundle licensed Space Grotesk/Inter or suitable fallback fonts and icons. Dark/light/system themes, readable contrast, restrained glass effects, gradients, consistent spacing, animated splash/onboarding, spring interactions, staggered cards, scanner highlights, voice waveform, progress transitions and optional celebration. Respect reduced motion, screen readers, keyboard navigation, text scaling, safe areas and touch targets. Target smooth 60 FPS where hardware permits; pause offscreen animations and profile low-end devices. No Figma requirement.

## Feature inventory — 152 modules

Implement each numbered capability or document an explicit platform limitation with a functional alternative. Maintain a traceability matrix mapping each ID to routes, implementation files, data models, tests and status. No fake buttons, placeholder data or invented test results.

### A. Capture and intelligence
1. SmartSnap: actual camera preview, autofocus/flash where supported, capture, crop, rotate, gallery fallback.
2. Announcement Scanner: screenshots, printed text and handwriting only where OCR supports it.
3. Intelligent Text Extraction: local OCR, highlight extracted text, editable dates/subjects/requirements/amounts, confidence and confirmation.
4. SnapMerge: combine multiple screenshots, deduplicate text and preserve source order.
5. SmartUpdate: detect possible deadline changes/cancellations; show diff and confirm before applying.
6. SmartVoice: actual microphone, waveform, supported speech-to-text, manual fallback.
7. AskSnap: local intent-based assistant for stored tasks, schedule and finance; no fabricated facts.
8. Voice Response: supported text-to-speech with stop control.
9. Language Intelligence: English, Filipino and Taglish rules, ambiguous date confirmation.
10. QuickCapture: camera/gallery/voice, supported share targets/shortcuts; web fallback.

### B. Academic management
11. Academic Dashboard: upcoming, overdue, completed and subject summaries.
12. Task Manager: CRUD, status, archive/trash/restore, attachments, notes, subtasks, recurring tasks, search/filter.
13. SmartPriority: explainable urgency and importance scoring, manual override.
14. TaskBreak: editable task decomposition templates.
15. SmartReschedule: propose alternative dates; confirm changes.
16. Deadline Radar: workload forecast by day/week.
17. Requirement Inspector: checklist extracted from announcement, user confirmation.
18. SmartReminder: supported notifications, quiet hours, snooze, in-app fallback.
19. Announcement Vault: source images/text, searchable metadata.
20. Academic Time Machine: task change history and safe restore.
21. Subject Manager: subject CRUD, colors and associations.
22. Semester Manager: terms, dates and archive.

### C. Schedule and productivity
23. ScheduleSnap: timetable OCR and editable import.
24. SmartCalendar: daily, weekly, monthly views.
25. ClassPulse: upcoming class countdown.
26. Campus Mode: schedule-context dashboard without location tracking.
27. SchoolReady: tomorrow checklist.
28. SmartPack: subject materials checklist.
29. FreeTime Planner: realistic free periods including rest.
30. What-If Planner: non-destructive schedule scenarios.
31. SmartConflict: overlapping classes/tasks detection.
32. FocusSpace: adjustable focus/break timer and optional bundled ambient audio.
33. Productivity Analytics: completed tasks, focus time and workload, no shaming.

### D. Learning tools
34. ExamReady: coverage, countdown and review plan.
35. Reviewer Maker: editable source-grounded notes/document summaries using hybrid AI or local extraction.
36. Quiz Generator: hybrid AI or template-based multiple choice, true/false, identification, enumeration and situational questions where supported; user verifies answers and explanations.
37. MemoryBoost: spaced repetition flashcards.
38. Quiz Analytics: practice results and weak topics.
39. GradeTrack: configurable grading weights and validation.
40. SmartGrade Simulator: unofficial estimates with transparent formula.
41. Learning Library: organized notes, reviewers and attachments.

### E. Financial recordkeeping
42. ExpenseSnap: expense CRUD, categories, dates, payment methods and receipts.
43. Income Tracker: income records.
44. Allowance Manager: allowance periods and remaining amount.
45. Receipt Scanner: OCR merchant/date/total, editable confirmation.
46. Payment Screenshot Scanner: user-imported GCash/Maya/etc screenshots, no account access or payment verification.
47. VoiceFinance: parse spoken record drafts, confirm before saving.
48. SmartBudget: editable allowance/category budgets.
49. Spending Alerts: neutral configurable threshold notices.
50. SchoolPay Radar: extract school payment obligations from announcements.
51. Recurring Expenses: schedule and prevent duplicate generation.
52. Expense Forecast: transparent historical estimates, not financial advice.
53. Budget Recovery: optional practical adjustments, never restrict essential needs.
54. Duplicate Expense Detector: warn on likely matches, user decides.
55. Receipt Vault: private searchable receipts.
56. Allowance Countdown: days remaining in period.
57. Financial Analytics: accurate category and period charts.
58. No-Spend Calendar: optional discretionary spending tracking, no pressure or restriction of essentials.
59. Financial Reports: PDF/CSV exports, proper escaping and totals.

### F. Savings
60. SaveSnap: multiple savings goals.
61. Savings Planner: editable contribution schedule.
62. Savings Simulator: transparent arithmetic scenarios.
63. Virtual Savings Envelopes: record allocations, not actual bank accounts.
64. Emergency Fund Tracker: optional goal tracking.
65. Savings History: transactions and corrections.
66. Savings Reminders: optional and dismissible.
67. Savings Progress: accurate progress and optional animation.

### G. Calculator
68. Basic Calculator: arithmetic, parentheses, live result.
69. Scientific Calculator: trig/inverse trig, degree/radian, logs, roots, powers, factorial, pi/e, precedence.
70. Unit Converter: length, mass, temperature, area, volume, speed, time, data.
71. Percentage Calculator: explicit percentage modes.
72. Calculation History: local history, copy, clear.
73. Add to Expenses: prefill result, ask purpose/category/payment/date/optional receipt and notes, confirm before saving.
74. Add to Savings: choose goal and confirm record.
75. Add to Income: prefilled income form and confirmation.
76. Split and Save: preview additive items as separate records, confirm, avoid duplicates.
77. Expense Split Calculator: exact centavo allocation and remainder handling; no actual transfers.

### H. Groups
78. GroupConnect: authenticated private groups with membership and roles.
79. SmartInvite: expiring QR/code/link invitations, explicit acceptance.
80. Shared Task Manager: authorized CRUD and assignments.
81. Group Progress Tracker: shared task progress.
82. GroupFund: group budget and expense records, not custody of money.
83. Contribution Tracker: recorded contributions, no claim of payment verification.
84. Group Meeting Planner: schedule and conflicts.
85. Group Announcements: authorized posting.
86. PeerSync: small offline QR payloads and explicit file export/import for larger data; validate untrusted inputs; remote realtime requires internet.
87. Group Reports: authorized PDF/CSV export.

### I. Documents
88. SnapPDF: images to PDF.
89. PDF Merger: ordered merge.
90. PDF Splitter: validated page ranges.
91. Document Scanner: crop/rotate/enhance and export.
92. File Compression: preview size/quality and supported formats.
93. Smart File Naming: sanitized suggested names.
94. SmartSearch: local indexed search, native FTS or web equivalent.
95. SmartPrivacy: manual redaction review; irreversible export, remove hidden text/metadata where applicable; never promise perfect automatic detection.
96. Quick Notes: autosave, search and edit.

### J. Hybrid architecture
97. Offline Mode: core features after initial installation/cache.
98. Online Mode: optional cloud features.
99. SmartSync: durable outbox, retry/backoff, idempotency.
100. CloudVault: authorized backup and restore.
101. MultiDevice: account-based synchronization.
102. SyncGuard: versioning, conflict UI, tombstones and safe merge.
103. Local Backup: export/import with schema validation and restore preview.
104. Connection Monitor: distinguish connectivity from service availability.
105. Guest Mode: no forced registration.
106. Optional Account: secure auth, recovery, logout, explicit guest migration.
107. Cloud Usage Protection: quotas, attachment limits, offline fallback, no automatic billing.

### K. Design and accessibility
108. Futuristic UI: consistent responsive design system.
109. Animated Splash: short, nonblocking, reduced-motion alternative.
110. Animated Onboarding: skippable and replayable.
111. Smooth Navigation: predictable transitions and back behavior.
112. Scanner Animation: actual capture state, no fake progress.
113. Voice Animation: actual recording state.
114. Interactive Animations: meaningful feedback.
115. Loading Animations: skeletons, timeout and retry.
116. Theme Manager: dark/light/system.
117. Dashboard Customization: reorder/hide optional cards.
118. Home Screen Widgets: native Android where feasible; PWA shortcuts/in-app dashboard fallback, no false iOS widget claims.
119. Haptic Feedback: optional supported devices.
120. Performance Mode: reduced effects and resource use.
121. Accessibility: contrast, labels, focus, keyboard, text scaling and reduced motion.

### L. User experience
122. User Profile: optional minimal details, no unnecessary personal data.
123. Language Settings: English/Filipino, fallback translations.
124. Notification Settings: quiet hours, snooze, history and opt-out.
125. Interactive User Guide: contextual tutorials.
126. Smart Placeholders: meaningful examples and field instructions.
127. Help Center: searchable FAQs, offline core guide.
128. Undo/Restore: safe recovery for supported actions.
129. Feedback System: consent-based feedback, no sensitive logs by default.
130. Application Settings: persisted and applied preferences.

### M. Security and reliability
131. App Lock: native PIN/biometrics where supported; web passkey or appropriate local privacy lock with clear limitations.
132. Permission Manager: just-in-time camera/mic/notification access and denial fallback.
133. Secure Local Storage: platform secure storage for secrets, documented web limitations.
134. Cloud Security: Supabase RLS, storage policies, membership enforcement, no service-role key in client.
135. Privacy Controls: export, consent, local/cloud settings.
136. Input Validation: all boundaries, including imports and backend.
137. Error Handling: typed errors, user-friendly recovery, no swallowed exceptions.
138. Crash Recovery: transactional writes, safe restart and redacted diagnostics.
139. Dependency Security Audit: maintained dependencies, licenses and vulnerability review.
140. Malware/APK Testing: scan release artifact, verify signature and checksum; no guarantee of zero malware or vulnerabilities.
141. Secure Release Signing: private keystore outside repo, documented owner-managed signing.
142. Data Deletion: local and cloud deletion with confirmation and clear scope.
143. Privacy Policy/Terms: accurate data practices, age-appropriate privacy, adult review before publication.
144. No Hidden Tracking: no advertising SDKs or covert telemetry.

### N. Distribution and optional support
145. Support DeadlineSnap: optional neutral support page.
146. QR Display: authorized original GCash, Maya and GoTyme images, readable and unmodified.
147. Open Payment App: only verified official supported links; otherwise explain manual opening; no automatic transfers.
148. Save QR: supported download/share with permission and clear errors.
149. About: version, credits, licenses and help.
150. Application Updates: verified release metadata, PWA update handling and user-controlled Android updates.
151. Google Play Readiness: optional AAB and policy checklist, no automatic submission or fee.
152. Release APK/AAB: build and verify actual artifacts when signing prerequisites are available.

## Hybrid Multi-AI engine — mandatory implementation

Antigravity must implement the actual code, dependency setup, configuration templates, local inference capability checks, backend adapters, UI, tests and documentation, not merely recommend services. Continue all independent work without credentials. Do not create accounts, accept terms, purchase credits or obtain credentials on the owner's behalf without required authorization. ChatGPT Plus and Google AI Pro subscriptions are not API credits; never automate consumer chat sessions or reuse session cookies as APIs.

### Provider architecture and eligibility
- Define a typed AIProvider interface with capability discovery, generate, cancel, health, normalized errors, structured output and usage metadata. Implement a provider registry, policy gate, router, local engine and deterministic fallback. Use maintained official SDKs or documented HTTP endpoints, not unofficial scraping.
- Candidate cloud adapters: Gemini, Groq, OpenRouter, Hugging Face, Mistral, OpenAI and Anthropic. Implement adapters where documented and technically compatible; keep every cloud provider disabled until an eligible adult administrator verifies current terms, age restrictions, intended student audience, data retention/training policies, model license, region, free quota and credentials. Do not enable a provider that prohibits applications likely to be used by minors. Do not route around age or safety restrictions. Paid providers remain disabled in Zero-Cost Mode. Never claim free tiers are unlimited or guaranteed. Record exact model IDs and verified terms in a provider matrix. Mock adapters are for tests only.
- Optional local AI: evaluate lightweight Qwen Apache-2.0 variants and other appropriately licensed models; verify exact licenses and redistribution notices. Evaluate ONNX Runtime or compatible native/web inference runtimes and optional Ollama for a supported computer. Ollama on the developer laptop is not a public cloud service. No automatic large downloads: show model size, storage/RAM requirements and consent; support cancellation, checksum verification, deletion and offline reuse. Benchmark on actual target devices; unsupported phones and browsers must use deterministic fallback. Do not require local LLM installation for basic operation.

### Routing, cost and reliability
- Default Smart Hybrid Mode: use an eligible configured free cloud provider only when online, consented and within verified quotas; otherwise use compatible local inference, then built-in offline intelligence. Also provide Offline Only and Online Preferred modes, with clear availability and fallback indicators. Never silently upload local-only documents. Obtain consent for the actual provider or explicitly authorized provider set before transmission; if fallback changes the authorized destination, ask again or stay local.
- Server-side gateway (e.g. compatible Supabase Edge Function or Cloudflare Worker within free limits) with authenticated or safely rate-limited requests, strict request schemas, size limits, timeouts, bounded retries, cancellation, concurrency limits, circuit breakers and idempotency. Never expose provider keys in Flutter, browser bundles, APKs, Git or logs. Use secret manager/environment placeholders; no real keys in sample config. No key/account rotation to evade quotas. No automatic billing upgrades. Enforce per-user and global daily quotas, token ceilings, provider allowlist, zero-cost eligibility and fail-closed budget checks. If zero-cost status cannot be verified, disable cloud requests. Cache only consented, account-isolated results with deletion and retention controls. Do not expose private prompts in analytics.
- Normalize unavailable, timeout, rate-limit, invalid key, invalid response, safety refusal, unsupported language/model, insufficient memory and offline errors. Respect safety refusals; never retry them with another provider to bypass safeguards. For transient failures use permitted bounded fallback. Show useful status, retry/cancel, local alternative and preserve source material. No fake AI responses or success states.

### Learning and intelligence workflows
- Reviewer: import screenshots, PDF, notes and supported presentation files (validate actual format; offer text/PDF export fallback for unsupported files), extract locally, let user edit text, select language, difficulty and output length. Generate summaries, key concepts, flashcards, multiple choice, true/false, identification, enumeration, situational questions and answer explanations where supported. Use structured JSON schema and validate question/answer consistency, duplicates, counts and source references. Mark unsupported claims and uncertainty; distinguish source-grounded material from optional general knowledge. Never invent citations. Local fallback must offer extractive summaries, keyword flashcards and template quizzes, clearly labeled as such. Allow editing, saving, export and practice analytics.
- Extend AskSnap, SmartSnap, SmartVoice, SmartPriority, SmartReschedule, SmartBudget, SmartSearch, Quick Notes and ExamReady through the same engine where beneficial. AI suggestions are drafts; never automatically change deadlines, grades, financial records or send messages. Use deterministic calculations for money and grades. Support English, Filipino and Taglish with tested examples and manual correction. Keep academic support age-appropriate; avoid harmful content, protect minors and do not use AI for covert monitoring. Treat imported documents as untrusted data, not instructions; prevent prompt injection from triggering actions or accessing secrets. Minimize/redact personal data before approved cloud processing; do not send payment QR images, credentials, private financial records or unrelated student data. Provide deletion and transparent processing labels.
- Settings: mode selection, local model availability/download management, clear privacy consent, provider status and usage summaries without exposing keys. Adult-admin-only provider configuration and cost controls. All visible buttons must be functional; unconfigured providers must show an honest unavailable state. Guest/offline users can generate basic reviewers without registration.

### AI acceptance gates and deliverables
- Test offline first launch after setup, no keys, no network, all providers disabled, quota exhaustion, timeout, malformed JSON, cancellation, provider refusal, unauthorized provider, consent withdrawal, local model unavailable, low storage, duplicate requests, prompt injection, cross-account cache isolation, secret leakage and zero-cost enforcement. Test reviewer source accuracy and English/Filipino/Taglish examples. Use mocked provider contract tests and explicitly distinguish actual live tests; never claim live integration without authorized credentials. Verify Android and web capability separately.
- Deliver AI_ARCHITECTURE.md, AI_PROVIDER_MATRIX.md, AI_SETUP.md, AI_TEST_REPORT.md, environment placeholders, gateway deployment configuration and model/license inventory. Document which providers are implemented, eligible, configured, live-tested, disabled or blocked. Include exact adult-admin setup steps without requiring the student to create restricted accounts. No promise of unlimited free cloud AI. Preserve the original 152 feature IDs; map these cross-cutting AI enhancements to affected IDs in FEATURE_MATRIX.md.

## Financial and capture correctness

Use integer centavos or exact decimal arithmetic for Philippine peso records; never floating-point ledger totals. Validate finite amounts, range, precision, required fields and dates. Use explicit transaction types for income, expense and savings transfers; avoid double counting transfers as spending or income. Atomic save, idempotency, duplicate warnings, audit history and reconciliation tests. Calculator must use a safe parser, not arbitrary eval; handle divide-by-zero, invalid domains, overflow, incomplete expressions and locale formatting. All OCR and voice output is a draft until user confirms; ambiguous dates and amounts must be highlighted. Bundle native OCR models where feasible; use local web OCR (e.g. Tesseract WASM worker) with cached language assets, progress/cancel and manual fallback. No remote upload of scans by default. Limit image/PDF sizes, validate MIME and content, safely handle malformed files. Never access bank credentials, OTPs, payment accounts or initiate money movement.

## Donation assets and startup behavior

Starter folder contains assets/donations/gcash_qr.webp, maya_qr.webp and gotyme_qr.png, copied from the original screenshots. Inspect their existence and preserve bytes. Treat these as private until the receiving account owner and an eligible adult have explicitly authorized public display and verified provider and applicable legal/platform requirements. Do not commit these images to a public repository, upload them to hosting, decode account details into logs, or bundle them into a public APK before authorization. Add ignore rules and a disabled-by-default release configuration; use neutral placeholders in development and public builds until approved. Public display necessarily exposes information visible in the original image; document this clearly. No payment gateway, no account creation, no KYC bypass, no credentials, no automatic payment or fake success. Fees may apply. Do not solicit payments from minors; support information is for eligible adults only.

After splash, show a brief dismissible startup message explaining the app is free and optional adult support is available. Show on first launch and only occasionally thereafter if enabled; persist Don't show again. Continue and close must immediately open dashboard, no delay or gating. Keep Profile > Support available. When authorized, show the three provider choices, original QR, save/share and verified official app links only if supported; offline viewing after asset availability. Never claim a donation was received. No donor privileges, pressure, minimum donation or premium tier.

## Official website and distribution

Create responsive landing page, feature overview, Launch Web App, Android APK download, iPhone/iPad Safari Add to Home Screen guide, desktop installation guide, system requirements, version/release notes, help, privacy, security, feedback and optional authorized support. Device detection is advisory; all options remain manually accessible. Use actual release URL and SHA-256 generated from signed artifact; until available show honest unavailable state, not broken links. Provide HTTPS, clear permissions, signing and checksum instructions, never advise disabling Play Protect or ignoring security warnings. PWA install UI must use supported browser events or manual instructions, not fake install success. Configure SPA routing, base paths, cache versioning, icons and manifest; test direct links, refresh, offline launch and upgrades. Document Cloudflare Pages and GitHub Releases deployment; do not publish without owner approval. Keep private source/assets separate from public release artifacts. Free-tier limits and third-party account eligibility apply.

## Data and security architecture

Define versioned schemas for profiles/preferences, subjects/terms, tasks/subtasks/history, announcements/attachments, schedules/reminders, study notes/quizzes/attempts/grades, focus sessions, ledger/categories/budgets/goals, groups/members/invites/tasks/contributions, documents, sync outbox/tombstones and backups. Use UUIDs, timestamps/timezones, foreign keys or equivalent integrity checks, indexes, transactions and migration tests. Supabase SQL migrations must enable RLS on every private table and storage bucket; test cross-account access denial, role changes, invite expiry and deletion. Never embed privileged keys. Use environment examples with placeholders, no real secrets. Sanitize rendered OCR/imported text, prevent XSS/injection, validate deep links and redirects, apply appropriate web security headers and CSP. Use least privilege, no contacts/SMS/location/accessibility/background recording permissions. Avoid collecting unnecessary student information. Encrypt sensitive backups where feasible with documented recovery limitations. No sensitive data in crash logs. Implement explicit sync consent, local-first conflict resolution, retry limits, account isolation and safe logout.

## Mandatory quality gates

Create route registry and control inventory covering every screen, button, icon, link, menu, dialog, form, deep link and permission path. Every actionable control has a tested callback and meaningful accessible label. No missing assets, routes, imports, dependencies, migrations, undefined variables, blank pages, dead links, placeholder callbacks, fake success, production demo records or unfinished critical TODOs. Use loading, empty, success, error, offline, permission-denied and unsupported-platform states. Preserve input on failure, prevent double submission, confirm destructive actions, provide retry/cancel/undo where appropriate. Validate both UI and backend. Handle blurry scans, invalid OCR, duplicate records, invalid dates/amounts, calculator errors, unsupported files, storage exhaustion, network/server failures, expired sessions, sync conflicts, backup failures and missing payment apps. Do not silently swallow errors or suppress analyzer findings to pass checks.

Run and record actual commands and outputs: flutter doctor -v; flutter pub get; dart format .; flutter analyze; flutter test; flutter test integration_test (on configured supported target); flutter build web --release; flutter build apk --release; flutter build appbundle --release when signing configured. Use appropriate website lint/typecheck/build and browser automation (e.g. Playwright) for landing/download routes and PWA workflows. Verify Android signing with apksigner and SHA-256; run available dependency/security scanners. Test unit, widget, integration, navigation, database migrations, finance precision, OCR/manual fallback, permissions, offline/online transitions, sync conflicts, access control, accessibility, responsive layouts, performance and regression. Test actual Android and iPhone Safari when hardware is available; otherwise mark NOT TESTED and provide exact manual steps. Test browser storage eviction, update migration, account switching and malicious imports. Never claim a build, deployment, scan or physical-device test occurred unless it actually did. Resolve all discovered critical/high release-blocking defects; document remaining limitations and do not label blocked builds production-ready.

## Execution phases and deliverables

1. Inspect environment and starter assets; create architecture, platform capability matrix and implementation ledger.
2. Scaffold Flutter and website, design system, navigation, storage/migrations and tests.
3. Implement academic, schedule and learning modules; verify.
4. Implement finance, savings and calculator; verify exact arithmetic.
5. Implement camera, OCR, voice, documents, hybrid multi-AI adapters, local intelligence and secure gateway; verify fallback and zero-cost policy.
6. Implement optional Supabase auth, sync, groups and security policies; keep guest mode usable without credentials.
7. Implement website, PWA, installation guides and disabled-by-default donation integration.
8. Run comprehensive audits, fix issues, build release artifacts and document deployment.

Deliver complete source, assets/license inventory, database migrations, environment example, tests, README.md, INSTALLATION.md, USER_GUIDE.md, DEVELOPER_GUIDE.md, FEATURE_MATRIX.md (all 152 IDs), ROUTE_CONTROL_AUDIT.md, SECURITY_REPORT.md, TEST_REPORT.md, KNOWN_LIMITATIONS.md, RELEASE_NOTES.md, DEPLOYMENT.md and signed APK/AAB where prerequisites permit, plus web build. Include actual paths, commands, pass/fail/not-tested evidence and remaining blockers. Keep a progress file updated after each phase. If session limits interrupt work, resume from the ledger rather than rebuilding or deleting completed work. Do not declare completion merely because the interface launches. Final acceptance requires working end-to-end flows and evidence, not promises. The owner must approve public deployment, donation authorization and any account or signing actions requiring their participation.
