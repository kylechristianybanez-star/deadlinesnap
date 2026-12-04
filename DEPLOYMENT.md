# DeadlineSnap — Zero-Cost Deployment Guide

**Important:** Do **not** deploy publicly, publish GitHub Releases, or enable `ENABLE_AUTHORIZED_DONATION_QRS=true` without explicit owner approval.

## 1. Free-Tier Architecture & Quotas
| Service | Role | Free-Tier Bounds (Subject to Provider Terms) | Fallback |
|---|---|---|---|
| **Cloudflare Pages** | Host `website/dist` (landing) + `build/web` (under `/app/`) | Unlimited static bandwidth, 500 builds/month | Run locally or any static HTTPS host |
| **GitHub Releases** | Host owner-signed public Android `.apk` & SHA-256 | Public repo release assets (<=2 GB/file) | Manual APK sideload / Play Store |
| **Supabase Free Tier (Optional)** | Auth, Postgres RLS, Private Storage, AI Gateway Edge Function | 500 MB DB, 1 GB storage, 50k MAU, 500k Edge Function invocations/month (pauses after 7d inactivity) | Full offline Guest Mode + Local JSON/AES Backups |
| **Cloudflare Workers (Optional Alt)** | Alternative AI Gateway (`cloudflare-worker/`) | 100k requests/day free tier | Built-in `LocalDeterministicAiEngine` |

Zero automatic paid upgrades are enabled anywhere. Client builds keep `ZERO_COST_MODE=true`.

## 2. Step-by-Step Deployment (After Owner Approval)
### A. Build Web App & Official Website
```powershell
flutter build web --release --base-href=/app/
Set-Location -LiteralPath 'D:\Brad\DeadlineSnap\website'
npm run build
```
Combine into a single Cloudflare Pages artifact folder:
- Copy `website/dist/*` -> `deploy_dist/`
- Copy `build/web/*` -> `deploy_dist/app/`
Deploy `deploy_dist/` to Cloudflare Pages (`_headers` and `_redirects` are already included in `website/public/`).

### B. Owner-Managed Android Release Signing & APK/AAB
1. Generate private keystore **outside** the repository (never commit `.jks` or `key.properties`):
   ```powershell
   keytool -genkey -v -keystore C:\Users\<USER>\keys\deadlinesnap-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias deadlinesnap
   ```
2. Create `D:\Brad\DeadlineSnap\android\key.properties` (gitignored):
   ```properties
   storePassword=<password>
   keyPassword=<password>
   keyAlias=deadlinesnap
   storeFile=C:/Users/<USER>/keys/deadlinesnap-release.jks
   ```
3. Build & verify signed artifacts:
   ```powershell
   flutter build apk --release
   flutter build appbundle --release
   apksigner verify --verbose build\app\outputs\flutter-apk\app-release.apk
   Get-FileHash -Algorithm SHA256 build\app\outputs\flutter-apk\app-release.apk
   ```
4. Update `website/public/release-metadata.json` (`available: true`, `signingStatus: "owner-signed"`, GitHub Releases `url`, `sha256`, `sizeBytes`) and redeploy website.

### C. Optional Supabase Setup
1. Create a free Supabase project, run `supabase/migrations/0001_initial_schema.sql`, and verify RLS with `supabase/tests/rls_verification.sql`.
2. Deploy `supabase/functions/ai-gateway/index.ts` and set server secrets (`ADULT_ADMIN_VERIFIED`, `ZERO_COST_MODE=true`, verified provider keys).
3. Pass `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=... --dart-define=AI_GATEWAY_URL=...` during build.
