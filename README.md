# Tufein Start (Android)

 Kleine WebView-app die `https://start.tufein.cloud/` full-screen opent.

- Package: `cloud.tufein.start`, minSdk 26, targetSdk 36, geen externe dependencies.
- Roadmap: `ROADMAP.md` · UX-notities: `docs/UX-NOTES.md` · CI: `.github/workflows/android.yml`.
- Pangolin-login (`app.pangolin.net`) blijft in de app; cookies/DOM-storage staan aan.
- Dashy-links die in een nieuw tabblad (`target=_blank`) openen, laden in dezelfde WebView.
- Terugknop gaat terug in de webgeschiedenis; downloads gaan naar de map Downloads.

## Bouwen

Vereist JDK 21 en Android SDK 36 (hier: `/tmp/opencode/jdk/jdk21` en `/tmp/opencode/android/sdk`).

```bash
export JAVA_HOME=/tmp/opencode/jdk/jdk21
export ANDROID_HOME=/tmp/opencode/android/sdk
./gradlew :app:assembleRelease :app:assembleDebug
```

Release-APK: `app/build/outputs/apk/release/app-release.apk` (kopie: `TufeinStart.apk` in de projectroot).

## Ondertekenen — bewaar dit!

De release wordt gesigneerd met `tufein-start-release.jks` + `keystore.properties`
(wachtwoord staat daarin) in deze map. Deze bestanden staan in `.gitignore`:
**bewaar ze op een veilige plek en commit ze nooit publiek.** Zonder deze keystore
kun je later geen updates meer installeren over een bestaande versie heen.

Voor een nieuwe versie: verhoog `versionCode`/`versionName` in `app/build.gradle` en bouw opnieuw.
