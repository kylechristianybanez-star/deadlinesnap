import "./styles.css";
import { FEATURES } from "./features";

interface ReleaseMetadata {
  version: string;
  releasedAt: string;
  webAppPath: string;
  androidApk: {
    available: boolean;
    signingStatus: string;
    url: string;
    sha256: string;
    sizeBytes: number;
    note: string;
  };
  donationQrsEnabled: boolean;
}

interface BeforeInstallPromptEvent extends Event {
  prompt: () => Promise<void>;
  userChoice: Promise<{ outcome: "accepted" | "dismissed" }>;
}

let deferredPrompt: BeforeInstallPromptEvent | null = null;
window.addEventListener("beforeinstallprompt", (e) => {
  e.preventDefault();
  deferredPrompt = e as BeforeInstallPromptEvent;
  const btn = document.getElementById("pwa-install-btn") as HTMLButtonElement | null;
  if (btn) {
    btn.disabled = false;
    btn.textContent = "Install Desktop / Chrome PWA";
  }
});

function detectDeviceAdvisory(): string {
  const ua = navigator.userAgent;
  if (/iPhone|iPad|iPod/i.test(ua)) {
    return "Advisory: iPhone/iPad detected — install via Safari Add to Home Screen (PWA). Android APKs do not run on iOS.";
  }
  if (/Android/i.test(ua)) {
    return "Advisory: Android detected — you can use the Web PWA immediately or download the verified Android APK when published.";
  }
  return "Advisory: Desktop browser detected — launch the Web App or install as a Desktop PWA.";
}

function escapeHtml(text: string): string {
  return text
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}

async function init(): Promise<void> {
  const root = document.getElementById("app");
  if (!root) return;

  let meta: ReleaseMetadata = {
    version: "1.0.0+1",
    releasedAt: "2026-12-04",
    webAppPath: "/app/",
    androidApk: {
      available: false,
      signingStatus: "awaiting-owner-keystore",
      url: "",
      sha256: "",
      sizeBytes: 0,
      note: "Awaiting owner release keystore signing.",
    },
    donationQrsEnabled: false,
  };

  try {
    const res = await fetch("/release-metadata.json");
    if (res.ok) {
      meta = (await res.json()) as ReleaseMetadata;
    }
  } catch {
    // Offline/local fallback keeps honest unavailable state
  }

  const categories = ["All", ...Array.from(new Set(FEATURES.map((f) => f.category)))];

  root.innerHTML = `
    <header class="nav">
      <div class="nav-inner">
        <span class="brand">DeadlineSnap</span>
        <nav class="nav-links" aria-label="Primary">
          <a href="#downloads">Downloads</a>
          <a href="#features">152 Features</a>
          <a href="#ios-guide">iPhone / iPad PWA</a>
          <a href="#security">Security & Privacy</a>
          <a href="#help">Help & Support</a>
        </nav>
      </div>
    </header>

    <main class="container">
      <section class="hero">
        <div class="hero-card">
          <div class="badges">
            <span class="badge">Zero-Cost Mode Default</span>
            <span class="badge">Offline-First Guest Mode</span>
            <span class="badge">No Ads · No Trackers</span>
            <span class="badge">v${escapeHtml(meta.version)}</span>
          </div>
          <h1>Hybrid Multi-AI Student Life OS</h1>
          <p class="muted">
            Snap class announcements, organize deadlines and schedules, convert documents to PDF,
            study with offline flashcards/quizzes, and track Philippine peso allowances with exact centavo precision.
          </p>
          <p class="muted" id="device-advisory">${escapeHtml(detectDeviceAdvisory())}</p>
          <div class="cta-row">
            <a class="btn btn-primary" href="${escapeHtml(meta.webAppPath)}">Launch Web App</a>
            <a class="btn btn-secondary" href="#downloads">Android APK & Install Guides</a>
            <button id="pwa-install-btn" class="btn" type="button" ${deferredPrompt ? "" : "disabled"}>
              ${deferredPrompt ? "Install Desktop / Chrome PWA" : "PWA Install (Use Browser Menu if Prompt Hidden)"}
            </button>
          </div>
        </div>
      </section>

      <section id="downloads">
        <h2>Downloads & Platform Installation</h2>
        <div class="grid">
          <article class="card">
            <h3>Android APK (GitHub Releases)</h3>
            <p class="muted" id="apk-status">
              ${
                meta.androidApk.available
                  ? `Signed APK v${escapeHtml(meta.version)} available.`
                  : `Unavailable for public download yet (${escapeHtml(meta.androidApk.signingStatus)}): ${escapeHtml(meta.androidApk.note)}`
              }
            </p>
            ${
              meta.androidApk.available && meta.androidApk.url
                ? `<a class="btn btn-primary" href="${escapeHtml(meta.androidApk.url)}">Download Release APK</a>
                   <p class="muted">SHA-256 Checksum:</p>
                   <div class="code-box">${escapeHtml(meta.androidApk.sha256)}</div>`
                : `<button class="btn" type="button" disabled>APK Pending Owner Release Signing</button>`
            }
            <p class="muted" style="margin-top:10px">
              Security note: Only install verified APKs matching the published SHA-256 checksum. Never disable Google Play Protect.
            </p>
          </article>

          <article class="card" id="ios-guide">
            <h3>iPhone & iPad (Safari Add to Home Screen PWA)</h3>
            <p class="muted">
              DeadlineSnap delivers an installable Safari Progressive Web App on iOS/iPadOS (not an Android APK or native App Store binary).
            </p>
            <ol class="muted">
              <li>Open the Web App URL in <strong>Safari</strong> on iPhone or iPad.</li>
              <li>Tap the <strong>Share</strong> icon (square with upward arrow).</li>
              <li>Scroll and tap <strong>Add to Home Screen</strong>, then tap <strong>Add</strong>.</li>
              <li>Launch once online to cache offline app assets and IndexedDB storage.</li>
            </ol>
          </article>

          <article class="card">
            <h3>Desktop Browser / PWA</h3>
            <p class="muted">
              Works on Chrome, Edge, Firefox, and Safari desktop over HTTPS. On Chromium browsers, click the install icon in the address bar or use the PWA button above when prompted.
            </p>
            <p class="muted">
              <strong>Requirements:</strong> Modern browser with IndexedDB & Service Worker support; Android 6.0+ (API 23+) for APK.
            </p>
          </article>
        </div>
      </section>

      <section id="features">
        <h2>152-Module Feature Explorer</h2>
        <div class="controls">
          <input id="feature-search" type="search" placeholder="Search all 152 features (e.g., Taglish, Centavo, SM-2, PDF)..." aria-label="Search features" />
          <select id="feature-category" aria-label="Filter category">
            ${categories.map((c) => `<option value="${escapeHtml(c)}">${escapeHtml(c)}</option>`).join("")}
          </select>
        </div>
        <p class="muted" id="feature-count">Showing ${FEATURES.length} of 152 features</p>
        <div class="feature-grid" id="feature-list"></div>
      </section>

      <section id="security">
        <h2>Privacy, Security & Zero-Cost Architecture</h2>
        <div class="grid">
          <article class="card">
            <h3>Privacy & Data Ownership</h3>
            <p class="muted">
              Guest Mode runs 100% locally in SQLite (Android) or IndexedDB (Web). Optional cloud sync uses Supabase Row-Level Security (RLS) with zero hidden trackers or ads.
            </p>
          </article>
          <article class="card">
            <h3>Hybrid Multi-AI Safety</h3>
            <p class="muted">
              Built-in offline extractive reviewers and quizzes work without API keys. Cloud AI gateways stay disabled by default until verified by an eligible adult administrator.
            </p>
          </article>
          <article class="card">
            <h3>Exact Peso Arithmetic</h3>
            <p class="muted">
              Financial records and bill splitting use integer centavos (never floating-point totals). Payment screenshot scanners create unverified drafts only.
            </p>
          </article>
        </div>
      </section>

      <section id="help">
        <h2>Release Notes, Help & Optional Adult Support</h2>
        <div class="grid">
          <article class="card">
            <h3>Release Notes (v${escapeHtml(meta.version)})</h3>
            <p class="muted">
              Initial production candidate release implementing 152 modules, SQLite + IndexedDB v2 migrations, Hybrid Multi-AI gateway templates, and Cloudflare Pages SPA headers.
            </p>
          </article>
          <article class="card">
            <h3>Feedback (Consent-Based)</h3>
            <p class="muted">
              No automatic diagnostics or logs are collected. Share feedback manually via repository issues or email without attaching private records.
            </p>
          </article>
          <article class="card">
            <h3>Optional Support (Adults Only)</h3>
            <p class="muted">
              ${
                meta.donationQrsEnabled
                  ? "Authorized adult-only support QRs are available inside the app under Profile > Support."
                  : "Donation QRs are disabled in this public website build until explicit owner and eligible-adult authorization."
              }
            </p>
          </article>
        </div>
      </section>
    </main>

    <footer class="container muted">
      <p>DeadlineSnap — Free, zero-subscription Student Life OS. Built with Flutter, Dart, TypeScript, and Vite.</p>
    </footer>
  `;

  const installBtn = document.getElementById("pwa-install-btn") as HTMLButtonElement | null;
  installBtn?.addEventListener("click", async () => {
    if (!deferredPrompt) return;
    await deferredPrompt.prompt();
    await deferredPrompt.userChoice;
    deferredPrompt = null;
  });

  const searchInput = document.getElementById("feature-search") as HTMLInputElement;
  const catSelect = document.getElementById("feature-category") as HTMLSelectElement;
  const listEl = document.getElementById("feature-list") as HTMLElement;
  const countEl = document.getElementById("feature-count") as HTMLElement;

  const renderFeatures = (): void => {
    const q = searchInput.value.trim().toLowerCase();
    const cat = catSelect.value;
    const filtered = FEATURES.filter((f) => {
      const matchCat = cat === "All" || f.category === cat;
      const matchQ =
        !q ||
        f.name.toLowerCase().includes(q) ||
        f.summary.toLowerCase().includes(q) ||
        String(f.id) === q;
      return matchCat && matchQ;
    });

    countEl.textContent = `Showing ${filtered.length} of 152 features`;
    listEl.innerHTML = filtered
      .map(
        (f) => `
        <div class="feature-item">
          <strong>#${f.id} ${escapeHtml(f.name)}</strong>
          <span class="muted">${escapeHtml(f.category)} · ${escapeHtml(f.summary)}</span>
        </div>`
      )
      .join("");
  };

  searchInput.addEventListener("input", renderFeatures);
  catSelect.addEventListener("change", renderFeatures);
  renderFeatures();
}

void init();
