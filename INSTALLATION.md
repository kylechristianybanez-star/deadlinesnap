# DeadlineSnap — Installation Guide

## 1. Web App & Desktop PWA
1. Open the deployed HTTPS URL (e.g., Cloudflare Pages) in Chrome, Edge, Firefox, or Safari.
2. **Launch once while online** so the service worker caches the application shell, fonts, and manifest for offline use.
3. On Chrome/Edge desktop, click the **Install** icon in the address bar (or the **Install Desktop / Chrome PWA** button on the website) to install as a standalone app.

## 2. iPhone / iPad (Safari Add to Home Screen PWA)
> DeadlineSnap provides an installable **Safari Progressive Web App** on iOS/iPadOS. Android `.apk` files cannot be installed on iPhone/iPad, and no native `.ipa` App Store binary is included without macOS/Xcode authorization.

1. Open the DeadlineSnap Web App URL in **Safari**.
2. Tap the **Share** button (square with upward arrow).
3. Select **Add to Home Screen** and tap **Add**.
4. Open DeadlineSnap from your Home Screen and load it once while online to cache offline assets.

## 3. Android APK
1. Download the owner-signed release APK from the official GitHub Releases link (once published by the owner).
2. Verify the file's SHA-256 checksum matches the published checksum in `release-metadata.json` / `RELEASE_NOTES.md`:
   ```powershell
   Get-FileHash -Algorithm SHA256 .\app-release.apk
   ```
3. Install normally via Android Package Installer (confirming Android's "Install unknown apps" prompt for your browser/file manager if sideloading). **Never disable Google Play Protect.**

## 4. Developer Build from Source
Prerequisites: Flutter `3.50.1+`, Dart `3.14.0+`, Eclipse Temurin JDK `17`, Android SDK `35`/`36`, Node.js `20+`.
```powershell
flutter pub get
flutter test
flutter build web --release
flutter build apk --release
```
For owner-signed Android releases, place your private `key.properties` outside Git at `android/key.properties` (already in `.gitignore`):
```properties
storePassword=<YOUR_STORE_PASSWORD>
keyPassword=<YOUR_KEY_PASSWORD>
keyAlias=<YOUR_KEY_ALIAS>
storeFile=<PATH_TO_KEYSTORE_JKS>
```
