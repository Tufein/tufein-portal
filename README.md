# Tufein Portal (Android + iOS)

Kleine WebView-app die `https://start.tufein.cloud/` (Homarr) full-screen opent —
als een echte app op je thuisscherm, met bewaarde login.

- **Android**: `app/` — Package `cloud.tufein.start`, minSdk 26, targetSdk 36, geen externe dependencies.
  De package-naam is bewust niet mee hernoemd toen de app Tufein Portal werd
  (v1.3): bestaande installaties updaten dan gewoon door en houden hun login-cookies.
- **iOS**: `ios/` — SwiftUI + WKWebView, bundle `cloud.tufein.portal`, iOS 17+.
  Bouw-instructies, signing en universal links: `ios/README.md`.
- **Icoon**: `brand/app-icon.svg` is de bron; PNG's voor beide platformen staan
  in de res-/assetmappen. Zie `brand/README.md`.
- Roadmap: `ROADMAP.md` · UX-notities: `docs/UX-NOTES.md` · CI: `.github/workflows/android.yml` + `ios.yml`.
- Pangolin-login (`app.pangolin.net`) blijft in de app; cookies/DOM-storage staan aan.
- Homarr-tegels die in een nieuw tabblad (`target=_blank`) openen, laden in dezelfde WebView.
- Terugknop/gebaar gaat terug in de webgeschiedenis; downloads gaan naar de map Downloads (iOS: via het deelblad naar Bestanden).

## Android bouwen

Vereist JDK 21 en Android SDK 36 (hier: `/tmp/opencode/jdk/jdk21` en `/tmp/opencode/android/sdk`).

```bash
export JAVA_HOME=/tmp/opencode/jdk/jdk21
export ANDROID_HOME=/tmp/opencode/android/sdk
./gradlew :app:assembleRelease :app:assembleDebug
```

Release-APK: `app/build/outputs/apk/release/app-release.apk` (kopie: `TufeinPortal.apk` in de projectroot).

## Ondertekenen — bewaar dit!

De release wordt gesigneerd met `tufein-start-release.jks` + `keystore.properties`
(wachtwoord staat daarin) in deze map. Deze bestanden staan in `.gitignore`:
**bewaar ze op een veilige plek en commit ze nooit publiek.** Zonder deze keystore
kun je later geen updates meer installeren over een bestaande versie heen.

Voor een nieuwe versie: verhoog `versionCode`/`versionName` in `app/build.gradle` en bouw opnieuw.
(iOS-versienummers staan in `ios/TufeinPortal.xcodeproj` onder MARKETING_VERSION/CURRENT_PROJECT_VERSION.)
